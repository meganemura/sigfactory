# frozen_string_literal: true

require_relative "field_pairs"

class ConstructorRank < FieldPairs
  def destinations(pool)
    copies = Hash.new { |h, k| h[k] = Set.new }
    pool.each do |slot|
      next unless slot.first == :f && single.fetch(slot).one?
      link = @links[single.fetch(slot).first]
      copies[link.first] << slot if link
    end
    pairs = Hash.new { |h, k| h[k] = Set.new }
    reached = Set.new
    constructor_sources do |param, node|
      targets = copies[param].dup
      targets << param if pool.include?(param)
      next if targets.empty?
      reached.merge(targets)
      yield targets, node if block_given?
      loop do
        recv = resolve(node.receiver)
        break unless recv.is_a?(Prism::CallNode) && !recv.attribute_write?
        pairs[[recv.name, node.name]].merge(targets)
        node = recv
      end
    end
    [reached, pairs]
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  counts = Hash.new { |h, k| h[k] = [0, 0, 0, 0] }
  rank_slots(ARGV, graph_class: ConstructorRank) do |graph, pool, unknown|
    rest = graph.partition(pool).fetch(:residual)
    reached, pairs = graph.destinations(pool)
    linked = pairs.values.reduce(Set.new, :merge)
    reached.each { |id| totals[[!!unknown, id.first, linked.include?(id), rest.include?(id)]] += 1 }
    offset = unknown ? 0 : 2
    (graph.edges.keys | graph.expanded.keys | pairs.keys).each do |pair|
      old = (graph.edges[pair] | graph.expanded[pair]) & pool
      counts[pair][offset] += old.size
      counts[pair][offset + 1] += (pairs[pair] - old).size
    end
  end
  changed = counts.select { |_, (a,b,c,d)| b+d > 0 }
  p totals
  p [changed.size, changed.values.map { |a,b,c,d| b+d }.max, changed.values.map(&:sum).max]
  p changed.select { |_, v| v.sum >= 10 }
end
