# frozen_string_literal: true

require "minitest/autorun"
require_relative "finder_population"

class FinderPopulationTest < Minitest::Test
  def test_multiple_writes_and_nullable_lookup
    model = FinderPopulation.new(<<~RUBY)
      class Shop < ApplicationRecord
        def restock
          true
        end
      end
      class Controller
        def load
          @a = Shop.find(input)
          @b = Shop.find_by(id: input)
        end
        def build
          @a = Shop.new
        end
        def save
          @a.restock
          @b.restock
        end
      end
    RUBY
    counts = Hash.new(0)
    model.audit(counts)
    assert_equal 2, counts[[:finder, :direct, :gain]]
    assert_equal 1, counts[:array_gain]
    assert_equal 1, counts[[:scalar, :direct, :gain]]
  end
end
