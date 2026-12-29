# frozen_string_literal: true

require "minitest/autorun"
require_relative "missing_sends"

class MissingSendsTest < Minitest::Test
  def reason(text)
    scan = Chain::MissingSends.new
    call = Prism.parse(text).value.statements.body.first
    scan.instance_variable_set(:@roots,{1=>call})
    scan.instance_variable_set(:@contexts,{1=>["::Shop",false,"run"]})
    scan.reason(1,{})
  end

  def test_no_constructor_assumption
    assert_equal :constructor,reason("Shop.new")
    assert_equal :block,reason("Shop.new { work }")
    assert_equal :safe,reason("shop&.items")
    assert_equal :no_chain,reason("items")
  end
end
