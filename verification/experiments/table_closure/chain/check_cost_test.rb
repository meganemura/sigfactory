# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_cost"

class CheckCostTest < Minitest::Test
  def test_charge_keeps_original_comparator
    f = Chain::Choices.new
    f.ways[:x] = [Set[:a]]
    f.ways[:y] = [Set[:b]]
    h = Chain::CheckCost.new([f], 2)
    assert_equal [0, 1, 2], (0..2).map { h.charge(_1).oracle([1]).first }
    assert_equal 2, h.budget
    [-1, 3, 0.5].each { |cost| assert_raises(ArgumentError) { h.charge(cost) } }
  end

  def test_paid_check_must_cover_the_absent_branch
    sweep = Object.new
    def sweep.anchor = [:a, :b]
    def sweep.scenarios = [:all_calls, :body_identity, :dispatch]
    def sweep.frontier(cut)
      f = Chain::Choices.new
      f.ways[:x] = [Set[:a]]
      f.ways[:y] = [Set[:a, :b]] if cut.include?(:dispatch)
      f
    end
    rows = []
    Chain::CheckCost.run(sweep) { |*row| rows << row }
    assert_equal [[0, 0, 0, 0, 1], [1, 1, 1, 1, 1], [2, 2, 2, 2, 0]], rows
  end
end
