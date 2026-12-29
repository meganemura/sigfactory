# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_pairs"

class ResidualPairsTest < Minitest::Test
  def test_constructor_is_not_an_unresolved_input
    m = ResidualPairs.new(<<~RUBY)
      class Shop < ApplicationRecord
        def load
          @shop = Shop.find(input)
        end
        def build
          @shop = Shop.new
        end
        def run
          @shop.restock
        end
        def identity
          self
        end
      end
    RUBY
    c = Hash.new(0)
    m.measure(c)
    assert_equal 1, c[:pair]
    assert_equal 1, c[[:pair, 0, 1]]
    assert_equal 1, c[[:pair, 1, 0]]
    assert_equal 1, c[[:pair, :reject_array]]
    assert_equal 1, c[[:self, false, :one]]
  end
end
