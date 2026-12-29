# frozen_string_literal: true

require "minitest/autorun"
require_relative "prefix_core"

class PrefixCoreTest < Minitest::Test
  def test_intersection_and_union_at_strict_increases
    rows = { a: [Set[:x]], b: [Set[:y]], c: [Set[:a, :z], Set[:b, :q]], d: [Set[:a, :r]],
             e: [Set[:a, :s]], f: [Set[:a, :t]], g: [Set[:x, :q]], h: [Set[:y, :z]] }
    solver = Chain::PrefixCore.new(rows)
    keys = rows.values.flatten.reduce(Set.new, :|).to_a
    states = solver.ranges
    states.each_with_index do |state, k|
      next if k.zero? || state.gain <= states[k-1].gain
      sets = keys.combination(k).map(&:to_set).group_by { solver.score(rows, _1) }
      ties = sets.fetch(sets.keys.max)
      assert_equal sets.keys.max, state.gain
      assert_equal ties.reduce(:&), solver.selected(state)
      assert_equal ties.reduce(:|), solver.selected(state.with(bits: state.possible))
    end
  end
end
