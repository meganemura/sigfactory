# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_results"

class CallbackResultsTest < Minitest::Test
  def family(source)
    Chain::CallbackResults.family(Prism.parse(source).value.statements.body.first)
  end

  def test_screen_only
    assert_equal :receiver_candidate,family("x.tap { 1 }")
    assert_equal :safe,family("x&.tap { 1 }")
    assert_equal :boolean_candidate,family("x.any?(&:valid?)")
    assert_equal :elements,family("x.map(&:size)")
    assert_equal :predicate,family("x.select { true }")
    assert_equal :block_value,family("x.then { 1 }")
    assert_equal :other,family("x.custom { 1 }")
    assert_equal :unknown,Chain::CallbackResults.family(nil)
  end
end
