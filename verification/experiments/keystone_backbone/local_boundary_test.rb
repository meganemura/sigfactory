# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_boundary"

class LocalBoundaryTest < Minitest::Test
  def test_block_parameter_and_capture
    m = LocalBoundary.new(<<~RUBY)
      class Shop
        def price(x)
          x.round
        end
        def stock(y)
          y.size
        end
        def run(z)
          list = [1]
          list.each do |item|
            price(item)
            stock(z)
          end
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 1, c[:nested]
    assert_equal 1, c[:captured]
    assert_equal 1, c[:formal]
    assert_equal 1, c[:stored_array]
  end
end
