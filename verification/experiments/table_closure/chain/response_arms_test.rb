# frozen_string_literal: true

require "minitest/autorun"
require_relative "response_arms"

class ResponseArmsTest < Minitest::Test
  def arms(text)
    Chain::ResponseArms.arms(Prism.parse("respond_to { |f| #{text} }").value.statements.body.first)
  end

  def test_do_not_conflate_registration_and_result
    assert_equal [:bare,:render],arms("f.html; f.json { render json: item }")
    assert_equal [:variant],arms("f.html { |v| v.phone }")
    assert_equal [:complex],arms("f.html if valid?")
    assert_equal [:complex],arms("other.json")
    assert_equal [:expression],arms("f.json { 42 }")
  end
end
