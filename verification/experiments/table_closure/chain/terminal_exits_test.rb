# frozen_string_literal: true

require "minitest/autorun"
require_relative "terminal_exits"

class TerminalExitsTest < Minitest::Test
  def screen(text)
    node = Prism.parse("def price; #{text}; end").value.statements.body.first
    Chain::TerminalExits.screen(node,Set["::Integer"])
  end

  def test_unknown_falsey_is_a_risk_not_a_witness
    assert_equal :falsey_risk, screen("cart && 1")
    assert_equal :outside, screen('cart ? 1 : "free"')
    assert_equal :covered, screen("cart ? 1 : 2")
    assert_equal :nonlinear, screen("return 1 if cart; 2")
  end
end
