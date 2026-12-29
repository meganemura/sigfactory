# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_opaque"

class JointOpaqueTest < Minitest::Test
  def test_reasons
    assert_equal [:hidden], Chain::JointOpaque.reasons(nil,"price")
    assert_equal [:no_location], Chain::JointOpaque.reasons(0,"price")
    assert_equal [:name,:internal], Chain::JointOpaque.reasons(["<internal:shop>",1,"cost"],"price")
    assert_empty Chain::JointOpaque.reasons(["/runbox/gems/shop.rb",1,"price"],"price")
  end
end
