# frozen_string_literal: true

require "minitest/autorun"
require_relative "review_occurrences"

class ReviewOccurrencesTest < Minitest::Test
  def test_same_name_and_equal_edges_do_not_establish_identity
    linked = Chain::Graph.new
    2.times { linked.add("shop",:return,stop: :receiver) }
    req = [nil,"price",nil,nil,0,["price"]]
    demands = {"shop"=>[req,req.dup]}
    fees = demands["shop"].each_with_index.map { |r,i| Chain::PathPrice.keys("shop",i,r,false).last }.to_set
    check = ->(graph,keys) { Chain::ReviewOccurrences.match(graph,linked,demands,Set["shop"],keys) }
    assert_equal :multiple, check.call(linked,fees)
    assert_equal :partial, check.call(linked,Set[fees.first])
    copy = Chain::Graph.new
    copy.rows["shop"] = linked.rows["shop"].reverse
    assert_equal :unmapped, check.call(copy,fees)
  end
end
