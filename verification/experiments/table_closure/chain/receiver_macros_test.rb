# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_macros"

class ReceiverMacrosTest < Minitest::Test
  def test_macro
    assert_equal :delegate, Chain::ReceiverMacros.macro([:delegate],nil,nil)
    assert_equal :class_attribute, Chain::ReceiverMacros.macro([:mattr_accessor],nil,nil)
    assert_equal :other_call, Chain::ReceiverMacros.macro([:custom],nil,nil)
  end
end
