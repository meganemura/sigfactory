# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_messages"

class JointMessagesTest < Minitest::Test
  def test_operator_results_can_be_overridden
    item = Class.new do
      def ==(other) = :custom
      def ! = :custom
    end.new
    assert_equal :custom, item == 1
    assert_equal :custom, !item
    assert_equal :operator, Chain::JointMessages.family("==")
    assert_equal :writer, Chain::JointMessages.family("[]=")
  end
end
