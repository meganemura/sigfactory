# frozen_string_literal: true

require "minitest/autorun"
require_relative "formal_tuples"

class FormalTuplesTest < Minitest::Test
  def test_required_keyword
    node = Prism.parse("def price(x, rate:, tax: 1); end").value.statements.body.first
    call = ->(text) { Prism.parse(text).value.statements.body.first }
    assert_equal :missing_keyword,Chain::FormalTuples.match(node,call.call("price(1)"))
    args = Chain::FormalTuples.match(node,call.call("price(1,rate: 2)"))
    assert_equal :default,args.fetch(:tax).first
    assert_equal :actual,args.fetch(:rate).first
  end
end
