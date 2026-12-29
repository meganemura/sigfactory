# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual"

class ResidualTest < Minitest::Test
  def test_residual_solver_matches_enumeration
    rng = Random.new(117)
    keys = (0...10).to_a
    30.times do
      rows = (0...14).to_h do |id|
        [id, Array.new(rng.rand(1..3)) { (keys - [id]).sample(rng.rand(1..4), random: rng).to_set }]
      end
      solver = Chain::Residual.new(rows)
      states = solver.ranges
      best = 0
      keys.size.succ.times do |k|
        best = [best, keys.combination(k).map { solver.score(rows, _1.to_set) }.max].max
        state = states[k] || states.last
        selected = solver.selected(state)
        assert_equal best, state.gain
        assert_operator selected.size, :<=, k
        assert_equal best, solver.score(rows, selected)
      end
    end
  end
end
