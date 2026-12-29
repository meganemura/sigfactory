# frozen_string_literal: true

require "minitest/autorun"
require_relative "premise_sweep"

class PremiseSweepTest < Minitest::Test
  def test_preserves_conjunction_and_allows_intermediate_review
    g = Chain::Graph.new
    g.add("a", :write, stop: :outside)
    g.add("b", :pass, source: "a")
    g.add("b", :pass, literal: "nil", requires: [:dispatch])
    g.add("c", :pass, source: "b")
    g.add("d", :pass, source: "b")
    sweep = Chain::PremiseSweep.new([[g, [], g.rows.keys]])
    assert_equal Set[[0, "a"]], sweep.anchor
    cut = sweep.frontier([:dispatch])
    assert_equal({ base: 0, fixed: 0, best: 2, cost: 1, retained: 0, forced: 1 },
                 sweep.compare(cut, sweep.anchor))
    assert_equal 3, sweep.frontier.score(sweep.frontier.ways, sweep.anchor)
  end

  def test_baseline_can_become_decision_dependent
    g = Chain::Graph.new
    g.add("a", :return, literal: "nil", requires: [:body_identity])
    g.add("b", :pass, source: "a")
    sweep = Chain::PremiseSweep.new([[g, [], g.rows.keys]])
    assert_equal 2, sweep.frontier.baseline
    cut = sweep.frontier([:body_identity])
    assert_equal 0, cut.baseline
    assert_equal 1, cut.score(cut.ways, Set[[0, "a"]])
  end
end
