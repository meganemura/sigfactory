# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_continuation"

class EntryContinuationTest < Minitest::Test
  def classify(body)
    tree = Prism.parse("def total(price); #{body}; end")
    assert tree.success?
    Chain::EntryContinuation.classify(tree.value.statements.body.first.body,:price)
  end

  def test_checks_do_not_transfer_to_original_input
    assert_equal :reject,classify("raise unless Integer === price; price")
    assert_equal :early_return,classify("return 0 unless price.is_a?(Integer); price")
    assert_equal :nominal,classify("price = lookup; raise unless price.kind_of?(Integer)")
    assert_equal :case,classify("case price; when Integer then price; end")
    assert_equal :conversion,classify("price.to_i")
    assert_equal :none,classify("cart.each { |x| x.is_a?(Integer) }")
  end
end
