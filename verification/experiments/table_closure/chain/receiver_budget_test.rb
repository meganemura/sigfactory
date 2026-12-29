# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_budget"

class ReceiverBudgetTest < Minitest::Test
  def test_joint_readiness_excludes_selected_target
    g = Chain::Graph.new
    %w[a b c d].each { g.add(_1, :return, stop: :receiver) }
    g.add("e", :return, literal: "::String")
    demands = { "a" => [["b"]], "b" => [["a"]], "c" => [["a"], ["b"]],
                "d" => [["e"]] }
    runs = [[g, [], g.rows.keys, [], demands]]
    f, counts = Chain::ReceiverBudget.plan(runs)
    assert_equal 3, counts[:review]
    assert_equal 1, counts[:baseline]
    assert_equal [0, 1], f.curves.first
    assert_equal Set[[0, "c"], [0, "d"]], Chain::ReceiverBudget.ready(runs, [[0, "a"], [0, "b"]])
  end

  def test_unmapped_and_self_dependency
    g = Chain::Graph.new
    %w[a b].each { g.add(_1, :return, stop: :receiver) }
    runs = [[g, [], g.rows.keys, [], { "a" => [[nil]], "b" => [["b"]] }]]
    assert_equal({ unmapped: 1, blocked: 1 }, Chain::ReceiverBudget.plan(runs).last)
  end
end
