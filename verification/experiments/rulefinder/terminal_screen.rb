# frozen_string_literal: true

require_relative "slot_rank"

def terminal_screen(graph, id, pair)
  return :not_return unless id.first == :r
  leaves = graph.single.fetch(id)
  return :exit unless leaves.one? && leaves.first
  n = leaves.first
  suffix = []
  while n.is_a?(Prism::CallNode) && n.receiver.is_a?(Prism::CallNode)
    return :safe if n.safe_navigation? || n.receiver.safe_navigation?
    return suffix.reverse if [n.receiver.name, n.name] == pair
    suffix << n.name
    n = n.receiver
  end
  :other
end

if __FILE__ == $PROGRAM_NAME
  rows = Hash.new { |h, k| h[k] = [] }
  rank_slots(ARGV) do |graph, pool, unknown|
    graph.edges.each do |pair, ids|
      (pool & ids).each do |id|
        result = terminal_screen(graph, id, pair)
        if result.is_a?(Array) && result.one?
          tail = graph.single.fetch(id).first
          result = [result, [tail.receiver, tail].map { |call| [args(call).map(&:type).uniq, !!call.block] }]
        end
        rows[pair] << [unknown ? :matched : :uncompared, result]
      end
    end
  end
  rows.each { |pair, xs| p [pair, xs.tally] if xs.size >= 10 }
end
