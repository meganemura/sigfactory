# frozen_string_literal: true

require "minitest/autorun"
require_relative "kind_price"

class KindPriceTest < Minitest::Test
  def test_zero_cost_is_optional_and_direct_choices_are_excluded
    rows = { a: [Set[:x]], b: [Set[:a, :y], Set[:x, :y]], c: [Set[:b, :z]], d: [Set[:y, :w]] }
    keys = %i[a b x y z w]
    subsets = (0..keys.size).flat_map { |k| keys.combination(k).map(&:to_set) }
    subsets.each do |paid|
      solver = Chain::KindPrice.new(rows, paid)
      curve = solver.ranges
      (0..paid.size).each do |k|
        best = subsets.filter_map { |s| solver.score(rows, s) if (s & paid).size <= k }.max
        state = curve[k] || curve.last
        inputs = solver.selected(state)
        assert_equal best, state.gain
        assert_equal best, solver.score(rows, inputs)
        assert_operator (inputs & paid).size, :<=, k
      end
    end
  end
end
