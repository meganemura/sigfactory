# frozen_string_literal: true

require_relative "../lean/selector_replay"

def closure(rules, seeds)
  known = seeds.dup
  loop do
    added = rules.filter_map { |target, deps| target if (deps - known).empty? }
    return known if (added - known).empty?
    known |= added
  end
end

nodes = [0, 1]
subsets = (0..2).flat_map { |size| nodes.combination(size).to_a }
rules = nodes.product(subsets)
lines = ["import DecisionReuse", "open Sigfactory.DecisionReuse Sigfactory.RecordClosure",
         "def stable (g : List Rule) (old : List Nat) := " \
         "(solve (replay g old)).all (solve g).contains"]
changed = 0
(0..rules.size).each do |size|
  rules.combination(size) do |g|
    graph = g.map { |target, deps| "(#{target},#{deps})" }.join(",")
    current = closure(g, [])
    subsets.each do |cache|
      same = closure(g, cache).sort == current.sort
      raise unless same == (cache - current).empty?
      changed += 1 unless same
      lines << "#guard stable [#{graph}] #{cache} == #{same}"
    end
  end
end
SelectorReplay.verify(lines)
puts "1024 graph/cache combinations passed, #{changed} changed closure"
