# frozen_string_literal: true

require "minitest/autorun"
require_relative "prior_exits"

class PriorExitsTest < Minitest::Test
  def route(body)
    node = Prism.parse("def sell; #{body}; end").value.statements.body.first
    Chain::PriorExits.route(node,node.body.body.last)
  end

  def test_distinguish_rhs_and_result
    assert_equal :send, route("x = item; x.price")
    assert_equal :call_result, route("x = item; x")
    assert_equal :container, route("x = []; x << 1; x")
    assert_equal :other, route("x = 1; x")
    assert_nil route("x = item if ready?; x")
  end
end
