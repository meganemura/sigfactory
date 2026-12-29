# frozen_string_literal: true

require "minitest/autorun"
require_relative "block_contracts"

class BlockContractsTest < Minitest::Test
  def test_roles_are_not_implementation_identity
    index = Chain::BlockContracts.new
    index.read(RBS::Parser.parse_signature(<<~RBS).last)
      class Shop
        def visit: () { () -> void } -> self
        def wrap: [A] () { () -> A } -> Array[A]
        def run: [A] () { () -> A } -> A
        alias other visit
        def price: () -> Integer
      end
    RBS
    assert_equal :self_type,index.classify([:visit])
    assert_equal :block_type,index.classify([:run])
    assert_equal :nominal,index.classify([:wrap])
    assert_equal :conflict,index.classify([:run,:visit])
    assert_equal :unknown,index.classify([:other])
    assert_equal :absent,index.classify([:price,:visit])
  end
end
