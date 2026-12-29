# frozen_string_literal: true

require "minitest/autorun"
require_relative "bundle_width"

class BundleWidthTest < Minitest::Test
  def test_weighted_joint_and_independent_components
    rows = { a: [Set[:x]], b: [Set[:a, :y], Set[:x, :y]], c: [Set[:b, :z]], d: [Set[:w]] }
    keys = %i[a b x y z w]
    subsets = (0..keys.size).flat_map { |k| keys.combination(k).map(&:to_set) }
    [2, 5].each do |width|
      subsets.each do |fixed|
        solver = Chain::BundleWidth.new(rows, fixed, width)
        curve = solver.ranges
        scores = subsets.map { |s| [s.sum { solver.price(_1) }, solver.score(rows, s)] }
        (0..scores.map(&:first).max).each do |k|
          state = curve[k] || curve.last
          inputs = solver.selected(state)
          assert_equal scores.filter_map { |cost, gain| gain if cost <= k }.max, state.gain
          assert_operator inputs.sum { solver.price(_1) }, :<=, k
          assert_equal state.gain, solver.score(rows, inputs)
        end
      end
    end
  end
end
