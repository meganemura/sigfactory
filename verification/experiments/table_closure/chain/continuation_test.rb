# frozen_string_literal: true

require "minitest/autorun"
require_relative "continuation"

class ContinuationTest < Minitest::Test
  def test_no_remaining_input
    assert_equal [0], Chain::ContinuationSolver.new({}).ranges.map(&:gain)
  end

  def test_reached_inputs_are_charged_once
    rows = { a: [Set[:x]], b: [Set[:a]], c: [Set[:a]], d: [Set[:y]], e: [Set[:x]] }
    prefix = Set[:x]
    rest, constant = Chain::Continuation.attach(Chain::Continuation.residual(rows, prefix))
    assert_equal 1, constant
    solver = Chain::ContinuationSolver.new(rest)
    curve = solver.ranges
    assert_equal [2, 3, 4], curve.map { _1.gain + constant }
    curve.each do |state|
      assert_equal state.gain + constant, solver.score(rows, solver.selected(state) | prefix)
    end
  end
end
