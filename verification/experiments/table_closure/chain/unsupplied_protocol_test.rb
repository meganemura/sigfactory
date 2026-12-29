# frozen_string_literal: true

require "minitest/autorun"
require_relative "unsupplied_protocol"

class UnsuppliedProtocolTest < Minitest::Test
  def profiles(body)
    tree = Prism.parse("def total(item); #{body}; end")
    assert tree.success?
    Chain::UnsuppliedProtocol.profiles(tree.value.statements.body.first,:item).map(&:sort)
  end

  def test_optional_selectors_are_not_obligations
    assert_equal [%w[price tax],%w[price]],profiles("item.price; item.tax if taxable")
    assert_equal [%w[price],[]],profiles("item&.price")
    assert_equal [%w[price tax],%w[price]],profiles("item.price || item.tax")
    assert_equal [%w[price],%w[price]],profiles("item.price; item.price")
  end
end
