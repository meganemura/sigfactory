# frozen_string_literal: true

require "minitest/autorun"
require_relative "model_actuals"

class ModelActualsTest < Minitest::Test
  def screen(text)
    method,*sites = Prism.parse("def f(shop); end; #{text}").value.statements.body
    args = method.parameters
    Chain::ModelActuals.screen(args,args.requireds.first,sites)
  end

  def test_only_negative_syntax_evidence
    assert_equal :nil,screen("f(nil)")
    assert_equal :literal,screen("f(3)")
    assert_equal :unknown,screen("f(other)")
    assert_equal :partial,screen("f(other); f(*args)")
    assert_equal :unsupported,screen("f(*args)")
  end
end
