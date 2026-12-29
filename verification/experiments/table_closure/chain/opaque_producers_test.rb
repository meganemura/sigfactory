# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_producers"

class OpaqueProducersTest < Minitest::Test
  def test_chain
    call = Prism.parse("shop.current.price").value.statements.body.first
    assert_equal :chain,Chain::OpaqueProducers.producer(call,nil,{})
  end
end
