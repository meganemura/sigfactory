# frozen_string_literal: true

require "minitest/autorun"
require_relative "send_reviews"

class SendReviewsTest < Minitest::Test
  def test_local_stop_before_a_review
    graph = Chain::Graph.new
    graph.add("cart",:return,stop: :container)
    req = ["cart",nil,nil,nil,0,["size"]]
    fee = Chain::PathPrice.keys("result",0,req,false).first
    graph.add("result",:gate,source: fee)
    graph.add("result",:return,source: "cart",requires: [:free_result])
    row = [graph,[],Set[],Set[fee]]
    args = [row,{"result"=>[req]},"result",Set[]]
    assert_equal :direct, Chain::SendReviews.trace(*args,family: :local).first
    assert_raises(RuntimeError) { Chain::SendReviews.trace(*args) }
  end

  def test_receiver_is_not_the_result
    graph = Chain::Graph.new
    graph.add("cart",:return,stop: :external_call)
    graph.add("alias",:pass,source: "cart")
    graph.add("price",:return,source: "cart",requires: [:free_result])
    request = ["cart",nil,nil,nil,0,["size"]]
    fee = Chain::PathPrice.keys("result",0,request,false).first
    graph.add("result",:gate,source: fee)
    graph.add("result",:return,source: "price")
    row = [graph,[],Set[],Set[fee]]
    classify = lambda do |root|
      request[0] = root
      Chain::SendReviews.trace(row,{"result"=>[request]},"result",Set[]).first
    end
    assert_equal :direct, classify.call("cart")
    assert_equal :forward, classify.call("alias")
    assert_equal :separate, classify.call("price")
    assert_equal :unmapped, classify.call(nil)
  end
end
