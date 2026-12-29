# frozen_string_literal: true

require "minitest/autorun"
require_relative "auxiliary_guards"

class AuxiliaryGuardsTest < Minitest::Test
  def test_conversion_is_only_a_guard_proposal
    graph = Chain::Graph.new
    graph.add("cart",:return,literal: "::Cart")
    graph.add("result",:return,source: "cart",requires: [:free_result])
    row = [graph,%w[cart result],Set[],Set[],Set[]]
    request = ["cart",nil,nil,nil,1,%w[to_s size]]
    fees = Chain::PathPrice.keys("result",0,request,false)
    args = [row,{"result"=>[request]},fees]
    plain,keys = Chain::AuxiliaryGuards.expand(*args)
    assert_equal 1, keys.size
    assert_equal ["cart"], Chain::GuardTable.new(plain).solve.values.keys
    trial, = Chain::AuxiliaryGuards.expand(*args,proposals: Chain::AuxiliaryGuards::PROPOSALS)
    table = Chain::GuardTable.new(trial).solve
    assert_equal keys.to_a, table.guards
    assert_equal Set["::String"], table.values.fetch(keys.first)
    refute table.values.key?("result")
    assert_equal 2, graph.rows.size
  end
end
