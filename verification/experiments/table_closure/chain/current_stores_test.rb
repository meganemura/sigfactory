# frozen_string_literal: true

require "minitest/autorun"
require_relative "current_stores"

class CurrentStoresTest < Minitest::Test
  def kind(source, owner = "::Shop")
    node = Prism.parse(source).value.statements.body.first
    Chain::CurrentStores.classify(node, [owner, false, "run"], ["Context", :shop])&.first
  end

  def test_scope
    assert_equal :direct, kind("Context.shop = item")
    assert_equal :scoped, kind("Context.set(shop: item) { work }")
    assert_equal :dynamic, kind("Context.set(**opts) { work }")
    assert_equal :internal, kind("self.shop = item", "::Context")
    assert_nil kind("self.shop = item")
    assert_nil kind("Context.set(item: item) { work }")
    assert_equal :bulk, kind("Context.attributes = values")
  end
end
