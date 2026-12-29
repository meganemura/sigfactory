# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_chains"

class OpaqueChainsTest < Minitest::Test
  def test_receiver_chain_excludes_argument_calls
    call = Prism.parse("shop.find(cart.id).price").value.statements.body.first
    assert_equal %i[shop find price], Chain::OpaqueChains.path(call).map(&:name)
  end
end
