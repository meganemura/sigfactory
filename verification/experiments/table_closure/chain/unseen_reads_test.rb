# frozen_string_literal: true

require "minitest/autorun"
require_relative "unseen_reads"

class UnseenReadsTest < Minitest::Test
  def use(body)
    node = Prism.parse("def sell(x); #{body}; end").value.statements.body.first
    Chain::UnseenReads.use(node,:x)
  end

  def test_position_of_read
    assert_equal :direct, use("return x if ready?; nil")
    assert_equal :receiver, use("x.price.to_s")
    assert_equal :inside, use("price(x)")
    assert_equal :elsewhere, use("price(x); nil")
    assert_equal :no_read, use("price")
  end
end
