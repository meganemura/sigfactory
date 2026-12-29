# frozen_string_literal: true

require "minitest/autorun"
require_relative "formal_exits"

class FormalExitsTest < Minitest::Test
  def route(body)
    node = Prism.parse("def sell(item); #{body}; end").value.statements.body.first
    Chain::FormalExits.route(node,node.body.body.last)
  end

  def test_argument_use_is_not_identity
    assert_equal :direct, route("item")
    assert_equal :reader, route("item.price")
    assert_equal :arguments, route("item[0]")
    assert_equal :block, route("item.map { nil }")
    assert_equal :chain, route("item.price.to_s")
    assert_nil route("item = nil; item")
  end
end
