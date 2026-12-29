# frozen_string_literal: true

require "minitest/autorun"
require_relative "prefix"

class PrefixTest < Minitest::Test
  def test_irrevocable_pair
    f = Chain::Prefix.new
    f.ways["x"] = [Set["a"]]
    4.times { |i| f.ways[i] = [Set["b", "c"]] }
    exact, = f.curves
    assert_equal 1, f.lower_bound(exact)
    assert_equal [0, 0, 4, 5], f.profile(exact, f.order(2))[:first]
    assert_equal [0, 1, 1, 5], f.profile(exact, f.order(2, first: "a"))[:first]
  end

  def test_lower_bound_against_all_ordered_pairs
    rng = Random.new(93)
    40.times do
      f = Chain::Prefix.new
      keys = (0..5).to_a
      keys.each { |x| f.ways[x + 10] = [Set[x]] }
      10.times { |i| f.ways[i + 20] = [keys.sample(2, random: rng).to_set] }
      exact, = f.curves
      bound = keys.permutation(2).map do |x, y|
        [exact[1] - f.score(f.ways, Set[x]), exact[2] - f.score(f.ways, Set[x,y])].max
      end.min
      assert_equal bound, f.lower_bound(exact)
    end
  end
end
