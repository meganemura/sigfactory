# frozen_string_literal: true

require "minitest/autorun"
require_relative "store_budget"

class StoreBudgetTest < Minitest::Test
  def test_non_nested_frontier
    rows = [[3, [:a], :x, :buy], [8, [:b, :c], :y, :sell]]
    result = Chain::StoreBudget.optimize(rows, b: ["nil", "::Shop"], c: ["nil", "::Shop"])
    assert_equal [[0, 1], [3, 1], [8, 1], [11, 1]], result[:frontier]
    assert_equal 8, result[:pair_only]
    assert_equal [8, 11], result[:remaining]
    assert_equal 0, result[:conflicts]
  end

  def test_disagreement
    result = Chain::StoreBudget.optimize([[2, [:a, :b], :x, :buy]], a: ["nil"], b: ["nil", "::Shop"])
    assert_equal 2, result[:conflicts]
  end
end
