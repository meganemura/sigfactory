# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_limits"

class PaidLimitsTest < Minitest::Test
  def test_grant_preserves_other_inputs_and_paid_review
    g = Chain::Graph.new
    ids = Array.new(10) { |i| "m:Shop#item#{i}" }
    ids.each { |id| g.add(id, :result, stop: :complex_call) }
    g.add("gate", :review, stop: :outside)
    g.add(ids.first, :gate, source: "gate")
    g.add(ids.last, :read, source: ids.first)
    data = [[g, ids, Set.new, Set["gate"], [], ids.to_h { |id| [id,:complex_call] }]]
    base, following, prices = Chain::PaidLimits.measure(data, :complex_call)
    assert_equal 8, base.size
    assert_equal Set[[0,ids.first], [0,ids.last]], following
    assert_equal({ review: 1 }, prices)
    assert_equal :complex_call, g.rows.fetch(ids.first).first.stop
  end
end
