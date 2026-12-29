# frozen_string_literal: true

require "minitest/autorun"
require_relative "arguments"

class ArgumentsTest < Minitest::Test
  def measure(body, args = '"item", 3')
    source = <<~SHOP
      class Shop
        def quote(owner) = owner.echo(#{args})
      end
      class Pen
        def echo(x, y) = x
      end
      class Book
        def echo(x, y)
          #{body}
        end
      end
    SHOP
    counts = Hash.new(0)
    Arguments.new.measure(source, counts)
    assert_equal 1, counts[[:open, :alternative]]
    counts
  end

  def test_same_argument
    assert_equal 1, measure("x")[[:lexical, :extra]]
    assert_equal 1, measure("y")[[:lexical, :alternative]]
    assert_equal 1, measure("y", "2, 3")[[:lexical, :extra]]
  end

  def test_rebinding_and_unresolved_arguments
    assert_equal 1, measure("x = 1\nx")[[:lexical, :alternative]]
    assert_equal 1, measure("x", "*values, 2")[[:lexical, :alternative]]
    assert_equal 1, measure("x", "other, 2")[[:lexical, :alternative]]
    assert_equal 1, measure("x", "2")[[:lexical, :alternative]]
  end
end
