# frozen_string_literal: true

require "minitest/autorun"
require_relative "producers"

class ProducersTest < Minitest::Test
  def audit(other)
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
        def item = flag ? Book.new : #{other}
        def quote = item.price
      end
    SHOP
    totals = Hash.new(0)
    Producers.new.audit(source, totals)
    assert_equal 1, totals[[:wide, :alternative]]
    totals
  end

  def test_coverage
    totals = audit("Pen.new")
    assert_equal 1, totals[[:receiver, :complete, 2]]
    assert_equal 1, totals[[:base, :extra]]
    assert_equal 1, audit("external")[[:base, :alternative]]
    assert_equal 1, audit("item")[[:base, :alternative]]
  end
end
