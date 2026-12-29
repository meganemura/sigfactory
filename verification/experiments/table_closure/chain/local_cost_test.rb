# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_cost"

class LocalCostTest < Minitest::Test
  def test_check_is_shared_across_descendants_and_review_can_bypass_it
    g = Chain::Graph.new
    g.add("a", :write, stop: :external)
    g.add("b", :pass, source: "a", requires: [:dispatch])
    g.add("b", :pass, literal: "nil", requires: [:dispatch])
    %w[c d].each { g.add(_1, :pass, source: "b") }
    f = Chain::LocalCost.new([[g, [], g.rows.keys]])
    assert_equal 4, f.population
    assert_equal [2, 0, 0], f.fee_range(1)
    assert_equal [3, 1, 1], f.fee_range(2)
    exact, _, picks = f.curves
    assert_equal [0, 2, 3], exact
    assert_equal exact, picks.map { f.replay(_1) }
    assert_equal 0, f.replay([[0, "a"]])
    assert_equal 0, f.replay([[0, "check:b"]])
  end

  def test_paid_baseline_remains_available
    g = Chain::Graph.new
    g.add("a", :return, literal: "nil", requires: [:dispatch])
    g.add("b", :pass, source: "a")
    f = Chain::LocalCost.new([[g, [], g.rows.keys]])
    assert_equal 2, f.baseline
    assert_empty f.ways
  end
end
