# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_tails"

class ExternalTailsTest < Minitest::Test
  def tail(text)
    Chain::ExternalTails.tail(Prism.parse("def f; #{text}; end").value.statements.body.first)
  end

  def test_exits
    assert_equal :literal,tail("1")
    assert_equal :early,tail("return if flag; 1")
    assert_equal :local,tail("x = make; x")
    assert_equal :control,tail("x; rescue; nil")
  end
end
