# frozen_string_literal: true

require "minitest/autorun"
require_relative "base_premises"

class BasePremisesTest < Minitest::Test
  def test_conditional_normal_exits
    tags = ->(code) { Chain::BasePremises.tags(Prism.parse(code).value.statements) }
    assert_equal Set["nil","::String"],tags.call('@name = "item" if enabled')
    assert_equal Set["true","false"],tags.call("enabled ? true : false")
    assert_nil tags.call("enabled ? lookup : false")
  end
end
