# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_unions"

class SingletonUnionsTest < Minitest::Test
  def test_keep_unknown_overload_and_missing_names
    index = Chain::SingletonUnions.new
    index.read(<<~RBS)
      class Shop
        def label: () -> String?
        def price: () -> (Integer | Float)
        def item: () -> String
                | (Integer) -> untyped
        alias cost price
      end
    RBS
    assert_equal :nullable,index.classify(%w[label])
    assert_equal :union,index.classify(%w[price])
    assert_equal :unknown,index.classify(%w[item])
    assert_equal :unknown,index.classify(%w[cost])
    assert_equal :missing,index.classify(%w[price missing])
  end
end
