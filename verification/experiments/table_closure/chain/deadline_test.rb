# frozen_string_literal: true

require "minitest/autorun"
require_relative "deadline"

class DeadlineTest < Minitest::Test
  def test_common_prefix_can_precede_both_finishes
    f = Class.new(Chain::Deadline) { def population = 10 }.new([], false)
    f.ways.merge!(a: [Set[:x]], b: [Set[:x]], c: [Set[:y]], d: [Set[:z]])
    solver = Chain::PrefixCore.new(f.ways)
    state = solver.ranges.fetch(2)
    core = solver.selected(state)
    union = solver.selected(state.with(bits: state.possible))
    assert_equal Set[:x], core
    assert_equal Set[:x, :y, :z], union
    lower, prefix = f.bound(core)
    upper, = f.bound(union)
    assert_equal 2, lower[1]
    assert_equal upper[1], lower[1]
    assert prefix.subset?(Set[:x, :y])
    assert prefix.subset?(Set[:x, :z])
  end
end
