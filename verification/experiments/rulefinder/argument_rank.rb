# frozen_string_literal: true

require_relative "local_rank"

class ArgumentRank < LocalRank
  attr_reader :nested, :receivers

  def initialize
    super
    @nested = Hash.new { |h, k| h[k] = Set.new }
    @receivers = Hash.new { |h, k| h[k] = Set.new }
  end

  def flow(n, id)
    super
    outer = resolve(n)
    return unless outer.is_a?(Prism::CallNode) && !outer.attribute_write?
    args(outer).each_with_index do |arg, i|
      break if arg.is_a?(Prism::SplatNode) || arg.is_a?(Prism::ForwardingArgumentsNode)
      if arg.is_a?(Prism::KeywordHashNode)
        next unless arg.elements.all? { |e| e.is_a?(Prism::AssocNode) && e.key.is_a?(Prism::SymbolNode) }
        names = arg.elements.map { _1.key.unescaped }
        next unless names.uniq == names
        names.zip(arg.elements).each { |key, e| record(e.value, outer, key, id) }
      else
        record(arg, outer, i, id)
      end
    end
  end

  def record(expr, outer, position, id)
    inner = resolve(expr)
    return unless inner.is_a?(Prism::CallNode) && !inner.attribute_write?
    source = inner.receiver
    @receivers[[inner.name, outer.name, position, id]] << [outer.receiver&.type,
      source.is_a?(Prism::CallNode) && source.name == :params, !outer.block && args(outer).one?,
      outer.safe_navigation? || inner.safe_navigation?]
    @nested[[inner.name, outer.name, position]] << id
  end
end

if __FILE__ == $PROGRAM_NAME
  counts = Hash.new { |h, k| h[k] = [0, 0, 0, 0] }
  totals = Hash.new(0)
  shapes = Hash.new { |h, k| h[k] = Hash.new(0) }
  rank_slots(ARGV, graph_class: ArgumentRank) do |graph, pool, unknown|
    offset = unknown ? 0 : 2
    old = (graph.edges.values + graph.expanded.values).reduce(Set.new, :merge)
    found = Set.new
    graph.nested.each do |key, ids|
      hits = ids & pool
      next if hits.empty?
      counts[key][offset] += hits.size
      counts[key][offset + 1] += (hits - old).size
      hits.each do |id|
        leaves = graph.single[id]
        direct = leaves.one? && leaves.first.is_a?(Prism::CallNode) && leaves.first.name == key[1]
        shapes[key][[offset, id.first, direct, graph.receivers[[*key, id]].to_a]] += 1
      end
      found.merge(hits)
    end
    totals[[offset, :overlap]] += (found & old).size
    (found - old).each { |id| totals[[offset, id.first]] += 1 }
  end
  p totals
  p [counts.size, counts.values.map { |a,b,c,d| a+c }.max, counts.values.map { |a,b,c,d| b+d }.max]
  p counts.select { |_, (a,b,c,d)| a+c >= 10 }
  p shapes.select { |k, _| counts[k][0] + counts[k][2] >= 10 }.values
end
