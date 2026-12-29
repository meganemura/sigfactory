# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_boundary"

class ExternalBoundaryTest < Minitest::Test
  def test_find_can_return_an_array
    model = ExternalBoundary.new(<<~RUBY)
      class Shop < ApplicationRecord
        def restock
          true
        end
      end
      class Controller
        def load
          @shop = Shop.find(input)
        end
        def save
          @shop.restock
        end
      end
    RUBY
    c = Hash.new(0)
    model.audit(c)
    assert_equal 1, c[[:combined, :multiple]]
    assert_equal 1, c[[:combined, :array_gain]]
    assert_equal 1, c[[:combined, :declared]]
    assert_equal 0, c[[:scalar, :array_gain]]
    assert_equal 1, c[[:scalar, :fixed]]
  end
end
