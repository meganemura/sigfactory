# frozen_string_literal: true

require "minitest/autorun"
require_relative "contract_pairs"

class ContractPairsTest < Minitest::Test
  def test_common_target_does_not_imply_common_receiver
    graph = Chain::Graph.new
    request = ["contract",nil,nil,nil,0,["price"]]
    demands = {"cart"=>[request]}
    fee = Chain::PathPrice.keys("cart",0,request,false).first
    graph.add("cart",:gate,source: fee)
    graph.add("cart",:return,source: "contract")
    graph.add("result",:return,source: "cart")
    graph.add("result",:return,source: "other")
    [fee,"contract","other"].each { |k| graph.add(k,:outside,stop: :outside) }
    row = [graph,[],Set["contract","other"],Set[fee]]
    trace = ->(paid) { Chain::ContractPairs.trace(row,demands,"result",paid).first }
    assert_equal :single_first, trace.call(Set["other"])
    assert_equal :partial, trace.call(Set[])
    assert_equal :separate, trace.call(Set["contract"])
    memo = "review:memo:field"
    graph.add("result",:gate,source: memo)
    graph.add(memo,:review,stop: :outside)
    row[3] << memo
    assert_equal :memo, trace.call(Set[])
  end
end
