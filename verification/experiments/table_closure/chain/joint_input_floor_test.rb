# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_input_floor"

class JointInputFloorTest < Minitest::Test
  def test_shared_and_solo
    solo = [0,:entry,"x",0]
    check = [0,:reviews,'review:["a",0,0]']
    contract = [0,:contracts,"contract"]
    needs = {a:[solo],b:[solo,check],c:[check,contract]}
    uses = {solo=>Set[:a,:b],check=>Set[:b,:c],contract=>Set[:c]}
    groups = Chain::JointInputFloor.partition(needs,uses)
    assert_equal [check,contract],groups[:all].keys
    assert_equal [check],groups[:both].keys
    alone = Chain::JointInputFloor.partition(needs,{check=>Set[:b]})
    assert_equal [check],alone[:without_contract].keys
    assert_equal [check],groups[:initial].keys
    assert_equal [Set[:b,:c],1,2,1],Chain::JointInputFloor.floor(groups[:all],1)
    assert_equal 0,Chain::JointInputFloor.floor(groups[:contracts],2).last
    assert_equal 2,Chain::JointInputFloor.floor(groups[:all],0).last
  end
end
