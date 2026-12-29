# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_roots"

class JointRootsTest < Minitest::Test
  def test_different_and_partial
    contract = "external:" + JSON.generate([["::Shop",false,"price"],nil])
    run = [nil,{},nil,nil,nil,{"item"=>[[nil,nil,nil,nil,1,["price","round"]]]}]
    first,last = Chain::PathPrice.keys("item",0,run.last["item"].first,false)
    fees = Set[first,last]
    assert_equal :different, Chain::JointRoots.classify(Set[contract,last],Set[contract],fees,run)
    assert_equal :partial, Chain::JointRoots.classify(Set[contract,first,last],Set[contract],fees,run)
  end
end
