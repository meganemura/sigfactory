# frozen_string_literal: true

require "minitest/autorun"
require_relative "placement"

class PlacementTest < Minitest::Test
  def test_audit_of_all_optimal_sets
    rng = Random.new(104)
    30.times do
      f = Chain::Placement.new
      keys = (0..5).to_a
      9.times do |id|
        f.ways[id] = Array.new(2) { (keys - [id]).sample(rng.rand(1..2), random: rng).to_set }
      end
      mask = f.ways.keys.sample(4, random: rng).to_set
      states = f.span(mask)
      seen = []
      (0..keys.size).each do |n|
        keys.combination(n) do |set|
          all = f.score(f.ways, set.to_set)
          marked = f.score(f.ways.slice(*mask), set.to_set)
          seen << [[all, -n], marked]
        end
        best = seen.map(&:first).max
        range = seen.select { _1.first == best }.map(&:last).minmax
        assert_equal [best.first, *range], (states[n] || states.last).deconstruct
      end
    end
  end
end
