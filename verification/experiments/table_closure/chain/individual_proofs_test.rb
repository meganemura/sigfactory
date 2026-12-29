# frozen_string_literal: true

require "minitest/autorun"
require_relative "individual_proofs"
require_relative "batch_floor"
require_relative "signature_floor"

class IndividualProofsTest < Minitest::Test
  def test_one_review_per_target_keeps_downstream
    g = Chain::Graph.new
    g.add("s",:input,stop: :outside)
    8.times { |i| g.add("m#{i}",:read,source: "s") }
    g.add("a",:return,literal: :available)
    data = [[g,g.rows.keys,Set.new,Set.new,[],{}]]
    trial = Chain::OutcomeChecks.gate(data,Chain::IndividualProofs.grants(data),[:reviewable])
    free, followers, prices = Chain::PaidLimits.measure(trial,nil)
    assert_equal 1, free.size
    assert_equal 9, followers.size
    assert_equal({review: 1}, prices)
    assert_equal 8, Chain::PaidLimits.measure(data,nil)[1].size
  end

  def test_disjoint_decision_budget
    assert_equal 15, Chain::BatchFloor.bound(20,2,[8,3,1],2,5)
    assert_equal 20, Chain::BatchFloor.bound(20,2,[8,3,1],2,10)
  end

  def test_signature_scope
    assert_equal "m:::Shop.sell", Chain::SignatureFloor.method_key("p:::Shop#self.sell(price)")
    assert_equal "m:::Shop#sell", Chain::SignatureFloor.method_key("p:::Shop#sell(price)")
    assert_nil Chain::SignatureFloor.method_key("v:::Shop@price")
  end
end
