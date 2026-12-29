# frozen_string_literal: true

require "minitest/autorun"
require_relative "private_returns"

class PrivateReturnsTest < Minitest::Test
  def test_only_immediate_producers_of_later_steps
    req = ["shop",nil,nil,nil,2,%w[cart items size]]
    checks = Chain::PathPrice.keys("result",0,req,false).map { |fee| [0,:reviews,fee] }
    demands = {"result"=>[req]}
    assert_equal %w[cart items], Chain::PrivateReturns.predecessors(checks,demands)
    assert_equal ["items"], Chain::PrivateReturns.predecessors(checks.values_at(0,2),demands)
  end
end
