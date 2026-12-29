# frozen_string_literal: true

require "minitest/autorun"
require_relative "capture_boundary"

class CaptureBoundaryTest < Minitest::Test
  def test_capture_with_and_without_later_overwrite
    model = CaptureBoundary.new(<<~RUBY)
      class Shop
        def price(x)
          x.round
        end
        def stock(y)
          y.size
        end
        def run
          a = 1
          b = []
          list.each do
            price(a)
            stock(b)
          end
          b = unknown
        end
      end
    RUBY
    c = Hash.new(0)
    model.audit(c)
    assert_equal 2, c[:sites]
    assert_equal 1, c[:multiple]
    assert_equal 1, c[:literal]
    assert_equal 1, c[[true, :bounded]]
  end
end
