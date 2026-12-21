# frozen_string_literal: true

require "tmpdir"
require "fileutils"

def subsets(items)
  (0..items.size).flat_map { items.combination(_1).to_a }
end

def pairs(entries)
  "[#{entries.map { |a,b| "(#{a},#{b})" }.join(',')}]"
end

# Build a derivation in rounds. Each newly reached tag is enqueued once.
def derive(roots, edges)
  facts = roots.uniq
  facts.each do |slot, tag|
    edges.each do |from, to|
      facts << [to, tag] if slot == from && !facts.include?([to, tag])
    end
  end
  facts
end

nodes = [0, 1]
lines = ["import CallerRoots", "open Sigfactory.CallerRoots"]
accepted = 0
subsets(nodes.product(nodes)).product(subsets(nodes.product(nodes))).each do |edges, roots|
  facts = derive(roots, edges)
  # Independent oracle on two nodes: any shortest path has length at most one.
  expected = nodes.product(nodes).select do |slot, tag|
    roots.include?([slot, tag]) || (edges.include?([1-slot, slot]) && roots.include?([1-slot, tag]))
  end
  raise unless facts.sort == expected.sort
  allowed = expected.map(&:first).uniq.sort == nodes
  accepted += 1 if allowed
  lines << "#guard check #{pairs(roots)} #{pairs(edges)} #{pairs(facts)} [] [0,1] == #{allowed}"
end
lines.concat([
  "#guard !check [] [(0,1),(1,0)] [(0,0),(1,0)] [] [0,1]",
  "#guard !check [(0,0)] [(0,1),(1,0)] [(0,0),(1,0),(0,1),(1,1)] [] [0,1]",
  "#guard !check [(0,0),(1,1)] [(0,1),(1,0)] [(0,0),(1,1)] [] [0,1]",
  "#guard !check [(0,0)] [(0,1)] [(0,0),(1,0)] [1] [1]",
  "#guard !check [(0,0)] [(0,1)] [(1,0),(0,0)] [] [1]",
  "#guard check [(0,0),(0,0)] [(0,1),(0,1),(1,0)] [(0,0),(1,0)] [] [1]",
  "#guard check [(0,0)] [(0,1),(1,2),(2,0)] [(0,0),(1,0),(2,0)] [] [2]"
])
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "CallerRoots.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{accepted}/256 graphs support both slots, seven extra cases passed"
