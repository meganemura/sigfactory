# frozen_string_literal: true

require "minitest/autorun"
require_relative "cached_receivers"

class CachedReceiversTest < Minitest::Test
  def shape(body)
    Chain::CachedReceivers.shape(Prism.parse("def items; @items ||= #{body}; end").value.statements.body.first)
  end

  def test_normal_constructor_branch_is_not_the_cached_value
    assert_equal ["@items","Cart"], shape("Cart.new(self)")
    assert_equal ["@items","Cart"], shape("begin; context = {}; Cart.new(context); end")
    assert_nil shape("begin; Cart.new; rescue; nil; end")
    assert_nil shape("other.new")
    probe = Chain::ReceiverFlow.steps([nil,nil,nil,nil,0,["size"]],{},Set["Cart",:unknown])
    assert_equal :unknown,Chain::ReceiverFlow.status(probe)
  end
end
