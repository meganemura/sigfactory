# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_origins"

class ReceiverOriginsTest < Minitest::Test
  def origin(expression)
    node = Prism.parse("def price(item); #{expression}; end").value.statements.body.first
    Chain::ReceiverOrigins.origin(node.body.body.last)
  end

  def test_root_of_receiver_chain
    assert_equal :self_chain, origin("cart.item.price")
    assert_equal :constant, origin("Shop.price")
    assert_equal :constant_chain, origin("Shop.new.price")
    assert_equal :local, origin("item.price")
    assert_equal :field, origin("@cart.item.price")
    assert_equal :expression, origin("[1].first")
  end
end
