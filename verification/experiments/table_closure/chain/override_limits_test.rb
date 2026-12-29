# frozen_string_literal: true

require "minitest/autorun"
require_relative "override_limits"

class OverrideLimitsTest < Minitest::Test
  def classify(body, mixin = {})
    scan = Chain::OverrideLimits.new
    scan.scan(Prism.parse("class Shop; def price; #{body}; end; end").value)
    modules = { "Shop" => { "objects" => %w[Shop Discount Base] },
                "Discount" => { "methods" => mixin },
                "Base" => { "methods" => { "price" => ["/app/base.rb",1,"price"] } } }
    scan.classify(modules).values.first
  end

  def test_first_definition_wins
    assert_equal :forward, classify("super")
    assert_equal :opaque, classify("super", "price" => nil)
    assert_equal :opaque, classify("super", "price" => ["/app/shop.rb",3,"cost"])
    assert_nil classify("super",nil)
  end

  def test_override_can_change_result
    assert_equal :app, classify("super.to_s")
    assert_equal :app, classify("return nil if closed?; super")
    assert_equal :app, classify("super { nil }")
  end
end
