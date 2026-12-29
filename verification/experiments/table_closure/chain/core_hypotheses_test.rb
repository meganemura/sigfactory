# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_hypotheses"

class CoreHypothesesTest < Minitest::Test
  def test_unanimous_explicit_overloads
    index = Chain::CoreHypotheses.new
    index.read("class Shop\n  def open?: () -> bool\n  def price: () -> Integer\nend")
    assert_equal "bool",index.guess(["open?"])
    assert_nil index.guess(["open?","price"])
    assert_nil index.guess(["unlisted"])
    index.read("class Market\n  def open?: () -> String\nend")
    assert_nil index.guess(["open?"])
  end
end
