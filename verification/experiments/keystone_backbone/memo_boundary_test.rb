# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_boundary"

class MemoBoundaryTest < Minitest::Test
  def test_other_store_and_inherited_input
    m = MemoBoundary.new(<<~RUBY)
      class Base
        def setup
          @price = 1
        end
      end
      class Shop < Base
        def price
          @price
        end
        def products
          @products ||= []
        end
        def names
          @names ||= []
        end
        def change
          @names = unknown
        end
        def show
          price.round
          products.size
          names.size
        end
      end
    RUBY
    c = Hash.new(0)
    m.measure(c)
    assert_equal 2, c[:memo]
    assert_equal 1, c[:sole]
    assert_equal 1, c[[false, :one]]
    assert_equal 1, c[:roots]
    # Both the field and its forwarding method depend on the same root.
    assert_equal 2, c[:bounded]
  end
end
