# frozen_string_literal: true

require "minitest/autorun"
require_relative "anchor_cost"

class AnchorCostTest < Minitest::Test
  def test_subtracts_contract_only_gains_and_keeps_joint_inputs
    g = Chain::Graph.new
    %w[x y z].each { g.add(_1, :write, stop: :input) }
    g.add("a", :pass, source: "x")
    g.add("b", :pass, source: "y")
    %w[a b].each { g.add("c", :pass, source: _1) }
    %w[c z].each { g.add("d", :pass, source: _1) }
    result = Chain::AnchorCost.trace(g, "x", Set["y", "z"], %w[x a b c d])
    assert_equal [1, 2, 3], result[:marginal]
    assert_equal 2, result[:contracts]
    assert_equal({ 1 => 1, 2 => 1, 3 => 1 }, result[:proof_sizes])
  end
end
