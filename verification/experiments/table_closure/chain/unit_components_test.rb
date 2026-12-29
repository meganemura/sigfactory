# frozen_string_literal: true

require "minitest/autorun"
require_relative "unit_components"

class UnitComponentsTest < Minitest::Test
  def test_ties_and_joint_inputs
    f = Chain::UnitComponents.new
    f.ways.merge!(a: [Set[:x]], b: [Set[:y]], c: [Set[:y]], d: [Set[:z, :w]], e: [Set[:y, :w]])
    keys, rest = f.split
    assert_equal [:x], keys
    curve = Chain::Residual.new(rest).ranges
    choices = %i[x y z w]
    (0..choices.size).each do |k|
      sets = (0..k).flat_map { |n| choices.combination(n).to_a }
      by_gain = sets.group_by { |s| f.score(f.ways, s.to_set) }
      top = by_gain.keys.max
      bounds = by_gain.fetch(top).map { |s| (s & keys).size }.minmax
      assert_equal [top, *bounds], Chain::UnitComponents.extrema(curve, keys.size, k)
    end
  end

  def test_full_groups_and_remainder
    curve = [0, 4, 5].map { Struct.new(:gain).new(_1) }
    (0..5).each do |budget|
      brute = [3, 3, 1].then do |groups|
        (0..[budget, groups.size].min).flat_map do |n|
          groups.combination(n).map { |g| g.sum + [0, 4, 5].fetch(budget - n, 5) }
        end.max
      end
      assert_equal brute, Chain::UnitComponents.extrema(curve, 7, budget, width: 3).first
    end
  end
end
