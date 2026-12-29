# frozen_string_literal: true

require_relative "field_origins"

class SiteRanking < FieldOrigins
  KINDS = %i[returns parameters fields copies methods all].freeze
  PREFIX = { returns: "m", parameters: "p", fields: "v" }.freeze

  def initialize(source)
    super(source, locals: true)
    align(FieldOrigins.new(source))
    @ids = @rows.keys | sites[:field]
    @finite = solve(:ordinary)
  end

  def selected?(kind, id, edges)
    return true if kind == :all
    return edges.one? if kind == :copies
    edges.size > 1 && PREFIX[kind] == id[0]
  end

  # A selected transfer requires a common label on all visible inputs.
  # A missing input contributes an unconstrained label, never a seed.
  def equations(kind, skip: nil)
    links = Hash.new { |h, k| h[k] = [] }
    seeds = Hash.new { |h, k| h[k] = [] }
    @rows.each do |id, edges|
      next unless selected?(kind, id, edges)
      next if Array(skip).include?(:opaque) && edges.any? { |e| e.message || (e.stop && !edge_domain(e, {}, :ordinary)) }
      next if Array(skip).include?(:nil) && edges.any? { |e| e.literal == "nil" }
      next if skip == :multiple && edges.size > 1
      edges.each do |edge|
        next if edge.message
        if edge.source
          links[id] << edge.source
          links[edge.source] << id
        elsif (atoms = edge_domain(edge, {}, :ordinary))
          seeds[id] << atoms
        end
      end
    end
    [links, seeds]
  end

  def models(kind, wide: false, forward: true, skip: nil)
    universe = @base | self.class.core.keys
    universe += %i[other1 other2] if wide
    links, seeds = equations(kind, skip: skip)
    labels = {}
    @ids.each do |root|
      next if labels.key?(root)
      group = Set[root]
      queue = [root]
      queue.each { |id| links[id].each { |x| queue << x if group.add?(x) } }
      domain = universe
      queue.each do |id|
        domain &= @finite[id] if forward && @finite.key?(id)
        seeds[id].each { |constraint| domain &= constraint }
        next unless kind == :methods && @scan.demands.key?(id)
        domain &= compare(id, wide: true, unknown: wide, open_lookup: true)[1]
      end
      queue.each { |id| labels[id] = domain }
    end
    labels
  end

  def measure(counts)
    f = models(:none)
    f.each_key { |id| counts[[:sites, id[0]]] += 1 }
    limits = [:opaque, :nil, [:opaque, :nil], :multiple].to_h { |k| [k, models(:returns, wide: true, skip: k)] }
    (KINDS + [:none]).each do |kind|
      combined = models(kind)
      wide = models(kind, wide: true)
      only = models(kind, forward: false)
      combined.each do |id, result|
        status = if result.empty?
                   :empty
                 elsif result.size > 1
                   :alternative
                 elsif f[id].one?
                   :forward
                 else
                   :extra
                 end
        counts[[kind, status]] += 1
        counts[[kind, :alone]] += 1 if only[id].one?
        counts[[kind, :alone_empty]] += 1 if only[id].empty?
        next unless status == :extra && wide[id] == result
        counts[[kind, :retained]] += 1
        if kind == :returns
          counts[[:labels, %w[nil true false ::String].include?(result.first) ? result.first : :other]] += 1
          limits.each { |k, trial| counts[[:kept, k]] += 1 if trial[id] == result }
          counts[[:partial, id[0]]] += 1 if limits[[:opaque, :nil]][id] == result
        end
        counts[[kind, :joint]] += 1 if only[id].size > 1
        counts[[kind, id[0]]] += 1
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| SiteRanking.new(Input.read(root)).measure(counts) }
  counts.keys.group_by(&:first).each { |k, keys| p [k, keys.to_h { |key| [key.last, counts[key]] }] }
end
