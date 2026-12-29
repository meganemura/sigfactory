# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_origins"

class SharedOriginsTest < Minitest::Test
  def test_two_calls_and_one_stored_result
    model = SharedOrigins.new(<<~RUBY)
      class Shop
        def source
          unknown
        end
        def run
          @first = source
          @second = source
          value = source
          @third = value
          @fourth = value
        end
      end
    RUBY
    c = Hash.new(0)
    model.measure(c)
    assert_equal 2, c[[:groups, :call]]
    assert_equal 1, c[[:groups, :expression]]
    assert_equal 1, c[:substitution]
  end
end
