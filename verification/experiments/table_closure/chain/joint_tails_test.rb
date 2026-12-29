# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_tails"

class JointTailsTest < Minitest::Test
  def test_early_return
    {"return x if x; 1"=>:control,"price"=>:call,"1"=>:literal}.each do |text,expected|
      node = Prism.parse("def item; #{text}; end").value.statements.body.first
      assert_equal expected, Chain::JointTails.shape(node.body)
    end
  end
end
