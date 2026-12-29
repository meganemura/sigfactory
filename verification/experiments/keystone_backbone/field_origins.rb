# frozen_string_literal: true

require_relative "field_domains"
require_relative "../table_closure/chain/locals"

class FieldOrigins < FieldDomains
  module Constructors
    def constructors = @constructors ||= {}.compare_by_identity

    def edge(target, kind, key, expr, requires = [])
      super.tap do
        next unless expr.is_a?(Prism::CallNode) && expr.name == :new
        dest = origin(expr, key)
        next unless dest && dest.last == "initialize"
        edge = graph.rows.fetch(target).last
        constructors[edge] = dest.first if edge.stop == :external_constructor
      end
    end
  end

  class Direct < FieldDomains::Source
    include Constructors
  end

  class Substituted < Chain::Locals
    include FieldDomains::Containers
    include Constructors
  end

  def initialize(source, locals: false)
    super(source, scanner: locals ? Substituted.new : Direct.new)
  end

  def edge_domain(edge, table, mode)
    if mode == :ordinary && @scan.constructors.key?(edge)
      return [@scan.constructors.fetch(edge)]
    end
    super(edge, table, :literal)
  end

  def align(other)
    raise unless demanded.sort == other.demanded.sort
    raise unless demanded.all? { |id| @scan.demands[id] == other.scanner.demands[id] }
    @base |= other.base + @scan.constructors.values + other.scanner.constructors.values
    other.base.replace(@base)
  end

  def scanner = @scan
  attr_reader :base

  def blockers(id, path = [])
    return [:cycle] if path.include?(id)
    return [:absent] unless @rows.key?(id)
    @rows[id].flat_map do |edge|
      next [] if edge.literal || edge.stop == :container
      next [edge.stop] if edge.stop
      next [:dispatch] if edge.message && !@closed[edge.source]
      source = edge.message ? "m:#{@closed.fetch(edge.source).type}##{edge.message}" : edge.source
      blockers(source, path + [id])
    end.uniq
  end

  # Only reject nil on an absent core method. No positive inventory
  # claim is made for any other candidate.
  def nil_check(id, mode, unknown: false, dynamic_nil: false)
    f, domain, = query(id, mode, dynamic: true)
    unless unknown
      domain = domain - %i[other1 other2]
      f = f - %i[other1 other2]
    end
    names = @scan.demands.fetch(id)
    missing = names - self.class.core.fetch("nil")
    r = dynamic_nil || missing.empty? ? domain : domain - ["nil"]
    [f, r, f & r]
  end

  def self.measure(source, counts)
    plain = new(source)
    local = new(source, locals: true)
    plain.align(local)
    full = (plain.base | core.keys).size
    plain.demanded.each do |id|
      original = plain.query(id, :literal).first
      reason = plain.reason(id)
      if original.size == full && [:opaque_write, :upstream].include?(reason)
        stops = plain.blockers(id)
        counts[[reason, stops.one? ? stops.first : :mixed]] += 1
        counts[[reason, :substitution]] += 1 if local.scanner.replaced.any? { |target,| target == id }
      end
      [plain, local].product([:literal, :ordinary]).each_with_index do |(model, mode), index|
        f, r, both = model.query(id, mode)
        nf, nr, nb = model.nil_check(id, mode)
        raise unless nf == f
        counts[[index, :nil_exclusion]] += 1 unless nr.include?("nil")
        counts[[index, :nil_empty]] += 1 if nb.empty?
        if nb.one? && nf.size > 1
          counts[[index, :nil_joint]] += 1 if nr.size > 1
          counts[[index, :nil_kept]] += 1 if model.nil_check(id, mode, unknown: true).last == nb
          counts[[index, :nil_dynamic]] += 1 if model.nil_check(id, mode, dynamic_nil: true).last == nb
          counts[[index, :nil_factory]] += 1 if model.nil_check(id, :literal).last == nb
          counts[[index, :nil_closed_empty]] += 1 if both.empty?
        end
        raise unless (f - original).empty?
        counts[[index, :reduced, reason, f.size]] += 1 if f.size < original.size
        counts[[index, :joint]] += 1 if f.size > 1 && r.size > 1 && both.one?
        [f, r, both].each_with_index do |set, i|
          status = if set.empty?
                     :empty
                   elsif set.size > 1
                     :alternative
                   elsif i.zero? || (i == 2 && f.one?)
                     :forward
                   else
                     :extra
                   end
          counts[[index, i, status]] += 1
        end
        next unless f.size > 1 && both.one?
        counts[[index, :kept]] += 1 if model.query(id, mode, unknown: true).last == both
        counts[[index, :dynamic]] += 1 if model.query(id, mode, dynamic: true).last == both
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| FieldOrigins.measure(Input.read(root), counts) }
  counts.each { |k, v| puts "#{k.join(' ')} #{v}" }
end
