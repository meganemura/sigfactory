# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_guards"

class PaidGuardsTest < Minitest::Test
  def test_paid_boundary_and_contract_preserve_unknown_alternatives
    graph = Chain::Graph.new
    graph.add("x",:pass,stop: :outside)
    graph.add("y",:pass,source:"x")
    graph.add("y",:pass,source:"contract")
    graph.add("y",:pass,stop: :outside)
    graph.add("z",:pass,source:"contract",requires:[:free_result])
    row = [graph,%w[x y z],Set["contract"],Set.new,[]]
    assert_empty Chain::PaidGuards.new(row,Set.new).solve.values
    table = Chain::PaidGuards.new(row,Set["x","contract"]).solve(max_classes: Float::INFINITY)
    assert_equal Set[[:paid,"x"],[:paid,"contract"]],table.values["y"]
    assert_equal 1,table.leaks["y"]
    assert_equal({"y"=>Set["y"]},table.support)
    refute table.values.key?("z")
  end
end
