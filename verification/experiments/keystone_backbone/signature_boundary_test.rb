# frozen_string_literal: true

require "minitest/autorun"
require_relative "signature_boundary"

class SignatureBoundaryTest < Minitest::Test
  def test_default_is_not_an_explicit_nil
    m = SignatureBoundary.new("")
    tree = Prism.parse("def f(x = 1, y: false); end; f; f(nil, y: true); f(**opts)").value
    method, omitted, supplied, opaque = tree.statements.body
    args = method.parameters
    assert_equal [:default, "false"], m.bind(args, :y, omitted).then { |k, n| [k, m.literal(n)] }
    assert_equal [:explicit, "nil"], m.bind(args, :x, supplied).then { |k, n| [k, m.literal(n)] }
    assert_equal [:explicit, "true"], m.bind(args, :y, supplied).then { |k, n| [k, m.literal(n)] }
    assert_equal [:unknown], m.bind(args, :y, opaque)
  end
end
