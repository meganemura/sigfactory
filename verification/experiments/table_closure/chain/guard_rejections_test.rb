# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_rejections"

class GuardRejectionsTest < Minitest::Test
  def test_boolean_does_not_include_nil
    tail = Prism.parse("item && valid").value.statements.body.first
    assert_equal :nil,Chain::GuardRejections.risk(Set["bool"],tail)
    assert_equal :both,Chain::GuardRejections.risk(Set["::String"],tail)
    assert_equal :no_falsey_gap,Chain::GuardRejections.risk(Set["bool","nil"],tail)
  end
end
