# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_expressions"

class ResidualExpressionsTest < Minitest::Test
  def test_alternatives
    parse = ->(text) { Chain::ResidualExpressions.tags(Prism.parse(text).value.statements.body.first) }
    assert_equal Set["::Integer","nil"],parse.call("case x; when 1; 2; end")
    assert_nil parse.call("case x; when 1; f; else; 2; end")
    assert_equal Set["::Symbol","false"],parse.call("(:ok rescue false)")
  end
end
