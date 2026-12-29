# frozen_string_literal: true

require "minitest/autorun"
require_relative "yields"

class YieldPathsTest < Minitest::Test
  def run_shop(body, params = "item")
    source = <<~SHOP
      class Book
        def price = "one"
      end
      class Pen
        def price = "two"
      end
      class Coin
        def price = 3
      end
      class Catalog
        def visit
          #{body}
        end
      end
      class Shop
        def load(list)
          list.visit { |#{params}| @item = item }
        end
        def quote = @item.price
      end
    SHOP
    counts = Hash.new(0)
    YieldPaths.new.inspect_inputs(source, counts)
    assert_equal 1, counts[:uses]
    assert_equal 1, counts[[:wide, :alternative]]
    counts
  end

  def test_second_site
    assert_equal 1, run_shop("yield Book.new\nyield Pen.new")[[:base, :extra]]
    assert_equal 1, run_shop("yield Book.new\nyield Coin.new")[[:base, :alternative]]
    assert_equal 1, run_shop("yield Book.new\nyield unknown")[[:base, :alternative]]
  end

  def test_second_label
    tuples = [[], ["::Catalog"], %w[::Book nil], %w[::Pen nil ::Coin], %w[::Book ::String], %w[::Coin ::Integer]]
    (0..tuples.size).each do |n|
      tuples.combination(n) do |choices|
        models = choices.product(%w[nil ::String ::Integer]).select { |row, t| (row[1] || "nil") == t }
        expected = if models.empty?
                     [:empty]
                   elsif models.any? { _1.last != models.first.last }
                     [:alternative]
                   else
                     [:extra, models.first.last]
                   end
        assert_equal expected, YieldPaths.second(choices)
        assert_equal [:alternative], YieldPaths.second(choices + [nil])
      end
    end
  end

  def test_destructuring_is_opaque
    counts = run_shop("yield self", "first, item")
    assert_equal 1, counts[:plain_pair]
    assert_equal 1, counts[[:index, 1]]
    assert_equal 1, counts[[:base, :alternative]]
  end
end
