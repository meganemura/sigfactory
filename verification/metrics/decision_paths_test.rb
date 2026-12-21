# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

lines = ["import DecisionPaths", "open Sigfactory.DecisionPaths"]
sets = [[], [0], [1], [0, 1]]
mixed = 0
sets.repeated_permutation(4) do |paths, left, right, known|
  evidence = [left, right]
  supported = paths.select { |p| !(evidence.fetch(p) & known).empty? }
  mixed += 1 if supported.any? && supported != paths
  expected = paths.any? && supported == paths
  lines << "#guard check #{paths} (fun p => if p == 0 then #{left} else #{right}) #{known} == #{expected}"
end

# Same method and line, distinct byte offsets. The second site also
# has two normal outcomes and a raising path that never enters sink.
class Relay
  attr_reader :seen

  def sink(x)
    @seen << x
    x
  end

  def run(text, flag)
    @seen = []
    [sink(1), sink(Integer(text, exception: flag))]
  end
end

source = Prism.parse_file(__FILE__)
raise unless source.success?
sites = []
queue = [source.value]
until queue.empty?
  node = queue.pop
  queue.concat(node.compact_child_nodes)
  sites << node.location if node.is_a?(Prism::CallNode) && node.name == :sink
end
raise unless sites.map(&:start_line).uniq.size == 1 && sites.map(&:start_offset).uniq.size == 2

relay = Relay.new
raise unless relay.run("2", true) == [1, 2] && relay.run("bad", false) == [1, nil]
begin
  relay.run("bad", true)
  raise "expected conversion failure"
rescue ArgumentError
  raise unless relay.seen == [1]
end
# 0 and 1 are Integer cases. 2 is nil. A wider claim needs its own proofs.
lines << "#guard check [0,1,2] (fun p => [p]) [0,1] == false"
lines << "#guard check [0,1,2] (fun p => [p+3]) [3,4,5] == true"
SelectorReplay.verify(lines)
puts "256 tables, #{mixed} partially supported, two sites and three conversion controls passed"
