# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_paths"

class LocalPathsTest < Minitest::Test
  def query(write, later = "")
    source = <<~SHOP
      class Book
        def initialize; end
        def price = "1"
      end
      class Pen
        def initialize; end
        def price = "2"
      end
      class Shop
        def item
          #{write}
          #{later}
          product
        end
        def quote = item.price
      end
    SHOP
    totals = Hash.new(0)
    LocalPaths.new.compare(source, totals)
    assert_equal 1, totals[:uses]
    assert_equal 1, totals[[:wide, :alternative]]
    totals
  end

  def test_two_producers
    counts = query("product = flag ? Book.new : Pen.new")
    assert_equal 1, counts[[:base, :extra]]
    assert_equal 1, query("product = Book.new")[[:base, :forward]]
  end

  def test_cover
    write = "product = Book.new"
    ["product = other if flag", "items.each { product = other }"].each do |change|
      counts = query(write, change)
      assert_equal 0, counts[:changed_uses]
      assert_equal 1, counts[[:base, :alternative]]
    end
    assert_equal 0, query("product = Book.new if flag")[:changed_uses]
  end
end
