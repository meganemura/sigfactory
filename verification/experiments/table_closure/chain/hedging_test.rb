# frozen_string_literal: true

require "minitest/autorun"
require_relative "hedging"

class HedgingTest < Minitest::Test
  def test_conflicting_reviews
    a, b = Array.new(2) { Chain::Choices.new }
    a.ways[:x] = [Set[:a]]
    b.ways[:x] = [Set[:b]]
    h = Chain::Hedging.new([a, b], 1)
    assert_equal 1, h.oracle([1, 1]).first
    assert_raises(ArgumentError, RuntimeError) { h.oracle([0, 0]) }
  end

  def test_weighted_bounds_and_witnesses
    rng = Random.new(97)
    30.times do
      keys = (0..5).to_a
      fs = Array.new(3) do
        f = Chain::Choices.new
        9.times do |i|
          next if rng.rand(3).zero?
          f.ways[i] = Array.new(2) { (keys - [i]).sample(rng.rand(1..2), random: rng).to_set }
        end
        f
      end
      h = Chain::Hedging.new(fs, 3)
      scores = (0..3).flat_map { |n| keys.combination(n).map { |xs| fs.map { _1.score(_1.ways, xs.to_set) } } }
      maxima = scores.transpose.map(&:max)
      assert_equal maxima, h.ceilings
      actual = scores.map { |row| maxima.each_index.map { |j| maxima[j] - row[j] } }
      opt = actual.map(&:max).min
      lower, weights, losses, selected = h.search(10)
      exact = actual.map { |row| h.dot(weights, row) }.min
      assert_equal Rational(exact, weights.sum).ceil, lower
      refined, chosen = h.refine(losses, selected)
      assert_operator lower, :<=, opt
      assert_operator opt, :<=, refined.max
      assert_operator refined.max, :<=, losses.max
      assert_operator chosen.size, :<=, 3
    end
  end
end
