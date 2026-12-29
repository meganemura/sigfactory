# frozen_string_literal: true

require "minitest/autorun"
require_relative "super_limits"

class SuperLimitsTest < Minitest::Test
  def forms(body)
    Chain::SuperLimits.new.super_forms(Prism.parse("def sell(x); #{body}; end").value)
  end

  def test_syntax_is_only_an_upper_screen
    assert_equal [:empty], forms("super()")
    assert_equal [:implicit], forms("x = nil; super")
    assert_equal [:explicit], forms("super(x.to_s) if enabled?")
    assert_empty forms('"super"')
  end
end
