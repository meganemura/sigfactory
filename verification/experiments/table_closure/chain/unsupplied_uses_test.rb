# frozen_string_literal: true

require "minitest/autorun"
require_relative "unsupplied_uses"

class UnsuppliedUsesTest < Minitest::Test
  def classify(body)
    tree = Prism.parse("def total(price); #{body}; end")
    assert tree.success?
    Chain::UnsuppliedUses.classify(tree.value.statements.body.first,:price)
  end

  def test_use_is_not_a_type
    assert_equal :forward,classify("charge(price)")
    assert_equal :receiver,classify("price.round")
    assert_equal :conversion,classify("price.to_s")
    assert_equal :no_read,classify("super")
    assert_equal :scope,classify("items.each { charge(price) }")
    assert_equal :mixed,classify("charge(price); price.round")
    assert_equal :write,classify("price = tax; price.round")
  end
end
