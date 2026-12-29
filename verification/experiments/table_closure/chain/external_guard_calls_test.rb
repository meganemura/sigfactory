# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_guard_calls"

class ExternalGuardCallsTest < Minitest::Test
  def proposal(text)
    tree = Prism.parse("def errors; #{text}; end")
    assert tree.success?
    Chain::ExternalGuardCalls.proposal(["::ActiveModel::Validations",false,"errors"],tree.value.statements.body.first)
  end

  def test_positional_rest_keeps_required_arguments
    fit = lambda do |form,count|
      params = Prism.parse("def run(#{form}); end").value.statements.body.first.parameters
      Chain::ExternalGuardCalls.rest_fit?(params,count)
    end
    assert fit.call("*filters",0)
    assert fit.call("key,*values,last",2)
    refute fit.call("key,*values,last",1)
    refute fit.call("*values,key:",2)
    refute fit.call("*values",nil)
  end

  def test_constructor_is_only_a_hypothesis
    assert_equal "::ActiveModel::Errors",proposal("@errors ||= Errors.new(self)")
    assert_equal "::ActiveModel::Errors",proposal("@errors ||= begin; prepare; Errors.new(self); end")
    assert_nil proposal("@errors ||= Other.new(self)")
    assert_nil proposal("@errors ||= begin; Errors.new(self); rescue; nil; end")
    assert_nil proposal("@errors ||= Errors.new(self); fallback")
  end
end
