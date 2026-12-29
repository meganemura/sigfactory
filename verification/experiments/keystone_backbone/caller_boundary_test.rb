# frozen_string_literal: true

require "minitest/autorun"
require_relative "caller_boundary"

class CallerBoundaryTest < Minitest::Test
  def test_unknown_candidate_blocks_closure
    model = CallerBoundary.new(<<~RUBY)
      class Shop
        def price(x)
          x.round
        end
        def stock(y)
          y.size
        end
        def run
          store.price(1)
          store.price(unknown)
          store.stock([])
        end
      end
    RUBY
    c = Hash.new(0)
    model.measure(c)
    assert_equal 2, c[:roots]
    assert_equal 2, c[:matched]
    assert_equal 1, c[:singleton]
    assert_equal 0, c[:finite]
  end
end
