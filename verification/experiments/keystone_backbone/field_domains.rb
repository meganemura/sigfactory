# frozen_string_literal: true

require_relative "message_intersection"

class FieldDomains < MessageIntersection
  module Containers
    def containers = @containers ||= {}.compare_by_identity

    def edge(target, kind, key, expr, requires = [])
      super.tap do
        if expr.is_a?(Prism::ArrayNode) || expr.is_a?(Prism::HashNode)
          edge = graph.rows.fetch(target).last
          raise unless edge.stop == :container
          containers[edge] = expr.is_a?(Prism::ArrayNode) ? "::Array" : "::Hash"
        end
      end
    end
  end

  class Source < Chain::Source
    include Containers
  end

  def initialize(source, scanner: Source.new)
    super(source, scanner: scanner)
    @tables = {}
  end

  def demanded
    sites[:field].select { |id| @scan.demands.key?(id) }
  end

  def reason(id)
    edges = @rows[id]
    return :absent unless edges
    return :no_visible_write if edges.any? { |e| e.stop == :no_visible_write }
    return :container_only if edges.all? { |e| e.stop == :container }
    return :opaque_write if edges.any?(&:stop)
    return :dispatch if edges.any?(&:message)
    :upstream
  end

  # nil is the full domain. Initialize at the greatest solution
  # so an ungrounded cycle never becomes a finite set by default.
  def edge_domain(edge, table, mode)
    return [edge.literal] if edge.literal
    if edge.stop == :container
      return %w[::Array ::Hash] if mode == :coarse
      return [@scan.containers.fetch(edge)] if mode == :literal
    end
    return nil if edge.stop
    return table[edge.source] unless edge.message
    fixed = @closed[edge.source]&.type
    table["m:#{fixed}##{edge.message}"] if fixed
  end

  def solve(mode)
    table = {}
    loop do
      changed = false
      @rows.each do |id, edges|
        inputs = edges.map { |e| edge_domain(e, table, mode) }
        next if inputs.include?(nil)
        labels = inputs.flatten.uniq.sort
        next if labels == table[id]
        table[id] = labels
        changed = true
      end
      return table unless changed
    end
  end

  def query(id, mode, **opts)
    f, r, = compare(id, wide: true, open_lookup: true, **opts)
    if mode != :prior
      table = @tables[mode] ||= solve(mode)
      f = table.fetch(id, f)
    end
    [f, r, f & r]
  end

  def audit(counts)
    demanded.each do |id|
      prior = query(id, :prior).first
      full = (@base | self.class.core.keys).size
      counts[reason(id)] += 1 if prior.size == full
      %i[prior union coarse literal].each do |mode|
        [{}, { unknown: true }, { dynamic: true }].each_with_index do |opts, i|
          f, r, both = query(id, mode, **opts)
          key = [mode, i]
          counts[key + [:narrower]] += 1 if i.zero? && f.size < prior.size
          counts[key + [:joint]] += 1 if f.size > 1 && r.size > 1 && both.one?
          [f, r, both].each_with_index do |labels, j|
            status = if labels.empty?
                       :empty
                     elsif labels.size > 1
                       :alternative
                     elsif j.zero? || (j == 2 && f.one?)
                       :forward
                     else
                       :extra
                     end
            counts[key + [j, status]] += 1
          end
          next unless i.zero? && f.size > 1 && both.one?
          counts[key + [:kept]] += 1 if query(id, mode, unknown: true).last == both
          counts[key + [:actual]] += 1 if query(id, :literal).last == both
          next unless mode == :coarse && reason(id) == :container_only
          counts[[:container, both.first, r.one? ? :alone : :joint]] += 1
          counts[:literal_forward] += 1 if query(id, :literal).first == both
          counts[:nil_retained] += 1 if ((f | ["nil"]) & r) == both
          counts[:writer_retained] += 1 if query(id, :prior, unknown: true).last == both
          counts[:dynamic_retained] += 1 if query(id, mode, dynamic: true).last == both
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| FieldDomains.new(Input.read(root)).audit(counts) }
  counts.each { |k, v| puts "#{Array(k).join(' ')} #{v}" }
end
