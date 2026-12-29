# frozen_string_literal: true

require "minitest/autorun"
require_relative "default_agreement"

class DefaultAgreementTest < Minitest::Test
  def screen(source)
    method,*calls = Prism.parse("def f(x=1);end; #{source}").value.statements.body
    params = method.parameters
    Chain::DefaultAgreement.compare(params.optionals.first,calls.map { |call| Chain::Binding.match(params,call) })
  end

  def test_omission_is_not_agreement
    assert_equal :only_omitted,screen("f()")
    assert_equal :agree,screen("f(); f(2)")
    assert_equal :different,screen("f(nil)")
    assert_equal :unknown_value,screen("f(value)")
    assert_equal :other_calls,screen("f(2); f(*args)")
  end
end
