# frozen_string_literal: true

require "minitest/autorun"
require_relative "robustness"

class RobustnessTest < Minitest::Test
  def test_remove_credited_targets_including_alternatives
    f = Chain::Robustness.new
    5.times { |i| f.ways[i] = [Set[:a, :b]] }
    f.ways[0] << Set[:c]
    f.ways[:a] = [Set[:c]]
    assert_equal [:a], f.omit_winners.ways.keys
    assert_equal 6, f.ways.size
  end

  def exhaustive(f, keys, width, picked = Set.new)
    now = f.score(f.ways, picked)
    moves = (1..width).flat_map do |size|
      (keys - picked.to_a).combination(size).map do |group|
        [Rational(f.score(f.ways, picked | group) - now, size), group]
      end
    end
    best = moves.map(&:first).max
    return [now] unless best&.positive?
    moves.select { _1.first == best }.flat_map { |_, group| exhaustive(f, keys, width, picked | group) }
  end

  def test_tie_bounds_against_global_orders
    rng = Random.new(94)
    15.times do
      f = Chain::Robustness.new
      keys = (0..4).to_a
      8.times do |i|
        group = i.even? ? keys.first(3) : keys.last(2)
        f.ways[i + 5] = [group.sample(rng.rand(1..2), random: rng).to_set]
      end
      [1, 2].each do |width|
        observed = f.components.map { |xs, rows| f.endpoints(xs, rows, width) }.transpose.map(&:sum)
        assert_equal exhaustive(f, keys, width).minmax, observed
      end
    end
  end
end
