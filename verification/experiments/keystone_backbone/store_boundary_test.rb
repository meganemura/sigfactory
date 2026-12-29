# frozen_string_literal: true

require "minitest/autorun"
require_relative "store_boundary"

class StoreBoundaryTest < Minitest::Test
  def test_parallel_parameters_and_unknown_tuple
    model = StoreBoundary.new(<<~RUBY)
      class Shop
        def initialize(price, name:)
          @price, @name = price, name
          @other, @rest = unknown
        end
        def run
          @price.round
          @name.size
          @other.size
          nil
        end
      end
    RUBY
    c = Hash.new(0)
    model.audit(c)
    assert_equal 3, c[:sites]
    assert_equal 2, c[:paired]
    assert_equal 1, c[:keyword]
    assert_equal 2, c[:open]
    assert_equal 0, c[:bounded]
  end
end
