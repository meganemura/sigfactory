# frozen_string_literal: true

require_relative "slot_rank"

def screen(graph, id, pair, unknown)
  return :caller_coverage if id.first == :p
  return :write_coverage if id.first == :f
  leaves = graph.single[id]
  return :exit_coverage unless leaves.one? && (tail = leaves.first)
  source = tail.receiver
  return :indirect unless source.is_a?(Prism::CallNode) && [source.name, tail.name] == pair
  return :dispatch if source.safe_navigation? || tail.safe_navigation?
  abrupt = false
  walk(tail) { |q| abrupt = true if q.is_a?(Prism::BreakNode) }
  return :break if abrupt
  return :signature if unknown && !unknown.include?(id)
  return :outside_contract unless source.block.is_a?(Prism::BlockNode) && args(source).empty? && !tail.block
  return :outside_contract unless args(tail).empty? ||
    (tail.name == :join && args(tail).one? && args(tail).first.is_a?(Prism::StringNode))
  :eligible
end

if __FILE__ == $PROGRAM_NAME
  # Only replay the generated block collection family. No new pair templates.
  require "open3"
  lean, trace, status = Open3.capture3(RbConfig.ruby, File.join(__dir__, "search.rb"))
  raise unless status.success? && lean == File.read(File.join(__dir__, "Rules.lean"))
  rules = trace.scan(/^(\w+)_(\w+) \[.*?\] => (\w+),/).to_h do |a, b, tag|
    [[a.to_sym, b.to_sym], RBS::Parser.parse_type("::#{tag.capitalize}").to_s]
  end
  rows = Hash.new { |h, k| h[k] = [] }
  rank_slots(ARGV) do |graph, pool, unknown|
    graph.edges.each do |pair, ids|
      (pool & ids).each do |id|
        rows[pair] << [unknown ? :matched : :uncompared, screen(graph, id, pair, unknown)]
      end
    end
  end
  rows.select { |_, xs| xs.size >= 10 }.each do |pair, xs|
    p [pair, xs.tally, rules[pair]]
  end
end
