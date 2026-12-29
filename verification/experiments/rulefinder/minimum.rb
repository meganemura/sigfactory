# frozen_string_literal: true

require_relative "query_space"

direct = ARGV == ["--direct"]
rows = QuerySpace::WORLDS.uniq
full = QuerySpace.infer(rows)
# Every tag of every reference rule must occur under its guard.
needs = full.flat_map do |cube, tags|
  tags.map do |tag|
    rows.each_index.select { |i| rows[i].last == tag && QuerySpace.matches?(cube, rows[i].first) }
  end
end.uniq
forced = needs.select { _1.one? }.flatten.uniq.sort
indices = rows.each_index.to_a
solutions = []
survivors = 0
(0..rows.size).each do |size|
  indices.combination(size) do |sample|
    next unless direct || needs.all? { |choices| sample.intersect?(choices) }
    survivors += 1
    solutions << sample if QuerySpace.infer(rows.values_at(*sample)) == full
  end
end
raise unless solutions.last == indices
p tested: 2**rows.size, forced: forced, survivors: survivors
p exact: solutions.map(&:size).tally
minimum = solutions.take_while { _1.size == solutions.first.size }
p minimum: minimum, mandatory: solutions.reduce(:&)
rows.each_with_index { |row, i| p [i, *row] }
