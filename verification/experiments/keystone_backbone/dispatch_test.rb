# frozen_string_literal: true

require "minitest/autorun"
require_relative "dispatch"

class DispatchTest < Minitest::Test
  def test_projection
    types = %w[::Integer ::String]
    (0..5).each do |n|
      (types + [nil]).repeated_permutation(n) do |outputs|
        models = (0...n).to_a.product(types).select { |i, t| !outputs[i] || outputs[i] == t }
        witness = models.first
        expected = if !witness
                     [:empty]
                   elsif models.any? { |_, t| t != witness.last }
                     [:alternative]
                   else
                     [:extra, witness.last]
                   end
        assert_equal expected, Dispatch.classify(outputs)
        assert_equal [:alternative], Dispatch.classify(outputs + [nil])
      end
    end
  end

  def test_missing_path
    totals = Hash.new(0)
    Dispatch.measure('class Shop; def quote(x) = x ? x.price : "free"; end', totals)
    assert_equal 1, totals[[:extra, :multi, true]]
    assert_equal 1, totals[[:multi, :open, :alternative]]
  end

  def test_shop
    source = <<~SHOP
      class Shop
        def quote(item) = item.price
      end
      class Book
        def price = "5"
      end
      class Pen
        def price = "7"
      end
    SHOP
    totals = Hash.new(0)
    Dispatch.measure(source, totals)
    assert_equal 1, totals[[:owners, 2, :extra]]
    assert_equal 1, totals[[:label, "::String"]]
    assert_equal 1, totals[[:single, :open, :alternative]]
    totals.clear
    Dispatch.measure(source.sub('"7"', '7'), totals)
    assert_equal 1, totals[[:owners, 2, :alternative]]
  end
end
