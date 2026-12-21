# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = ["import RecordCorrelation", "open Sigfactory.RecordCorrelation Sigfactory.RecordMerge",
         "def arms (a b : Cell) : Arms := fun flag => if flag then a else b",
         "def covers (a b : Arms) := (paired a b).contains (choose (a true) (b false)) && " \
         "(paired a b).contains (choose (a false) (b true))"]
cells = [{}, { x: nil }, { x: "book" }, { x: 2 }]
encode = ->(h) { h.key?(:x) ? "(some #{[nil, 'book', 2].index(h.fetch(:x))})" : "none" }
widened = 0
cells.repeated_permutation(4) do |a, b, c, d|
  observed = [true, false].map do |flag|
    left = flag ? a : b
    right = flag ? c : d
    left.merge(right)
  end
  complete = ([a.merge(d), b.merge(c)] - observed).empty?
  widened += 1 unless complete
  args = [[a, b], [c, d]].map { |pair| "(arms #{pair.map(&encode).join(' ')})" }.join(" ")
  lines << "#guard paired #{args} == [#{observed.map(&encode).join(',')}]"
  lines << "#guard covers #{args} == #{complete}"
end
SelectorReplay.verify(lines)
puts "#{cells.size**4} arm assignments passed, #{widened} widen under independent guards"
