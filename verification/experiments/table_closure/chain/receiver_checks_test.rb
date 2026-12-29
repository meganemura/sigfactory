# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_checks"

class ReceiverChecksTest < Minitest::Test
  def test_constructor_is_only_a_candidate
    tree = Prism.parse("def item; @item ||= Shop.new; end").value
    assert_equal [:constructor,"Shop"], Chain::ReceiverChecks.classify_body(tree.statements.body.first.body,tree)
    shop = Class.new { def price = 1 }
    item = shop.new
    def item.price = "other"
    assert shop === item
    refute_equal shop,item.method(:price).owner
  end
end
