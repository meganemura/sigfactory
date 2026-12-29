# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_screen"

class GuardScreenTest < Minitest::Test
  def test_guard_kind_preserves_placement_uncertainty
    method = Prism.parse("def price; cart && 1; end").value.statements.body.first
    bodies = {"price"=>[method]}
    types = Set["::Integer"]
    assert_equal :nil_only, Chain::GuardScreen.kind("price",Set["nil"],bodies)
    assert_equal :falsey_risk, Chain::GuardScreen.kind("price",types,bodies)
    assert_equal :entry, Chain::GuardScreen.kind("p:price",types,bodies)
    assert_equal :write, Chain::GuardScreen.kind("v:price",types,bodies)
    assert_equal :unknown, Chain::GuardScreen.kind("price",types,{})
  end
end
