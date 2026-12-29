# frozen_string_literal: true

require "minitest/autorun"
require_relative "call_links"

class CallLinksTest < Minitest::Test
  def shape(text, reason = :complex_call)
    node = Prism.parse(text).value.statements.body.last
    Chain::CallLinks.shape(node, reason)
  end

  def test_shape_is_not_a_contract
    assert_equal :transaction, shape("shop.transaction { price }")
    assert_equal :safe_send, shape("shop&.transaction { price }")
    assert_equal :forwarded_block, shape("prices.map(&:to_s)")
    assert_equal :mapped_elements, shape("prices.map { |v| v.to_s }")
    assert_equal :filtered_collection, shape("prices.select { |v| v > 0 }")
    assert_equal :operator, shape("price + tax", :receiver)
    assert_equal :chained_receiver, shape("shop.prices.first", :receiver)
    assert_equal :exception, shape("raise error", :external_call)
  end
end
