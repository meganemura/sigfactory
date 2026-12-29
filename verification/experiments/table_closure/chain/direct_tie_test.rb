# frozen_string_literal: true

require "minitest/autorun"
require_relative "direct_tie"

class DirectTieTest < Minitest::Test
  def test_tie_across_residual_splits
    rows = { a: [Set[:x]], b: [Set[:y]], c: [Set[:a, :z], Set[:b, :q]], d: [Set[:a, :r]],
             e: [Set[:a, :s]], f: [Set[:a, :t]], g: [Set[:x, :q]], h: [Set[:y, :z]] }
    solver = Chain::DirectTie.new(rows)
    keys = rows.values.flatten.reduce(Set.new, :|).to_a
    curve = solver.ranges
    best = [0, 0]
    (0..keys.size).each do |k|
      keys.combination(k) do |choices|
        best = [best, [solver.score(rows, choices.to_set), -(choices & rows.keys).size]].max
      end
      state = curve[k] || curve.last
      inputs = solver.selected(state)
      assert_operator inputs.size, :<=, k
      assert_equal best, [state.gain, -state.direct.bit_count]
      assert_equal best, [solver.score(rows, inputs), -(inputs & rows.keys).size]
    end
  end
end
