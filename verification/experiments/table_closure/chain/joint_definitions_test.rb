# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_definitions"

class JointDefinitionsTest < Minitest::Test
  def test_opaque_never_disappears
    info = ["/runbox/app/shop.rb",1,"price"]
    assert_equal :single, Chain::JointDefinitions.status([info,info],"price")
    assert_equal :opaque, Chain::JointDefinitions.status([info,nil],"price")
    assert_equal :opaque, Chain::JointDefinitions.status([info],"other")
    assert_equal :multiple, Chain::JointDefinitions.status([info,[info.first,2,"price"]],"price")
  end
end
