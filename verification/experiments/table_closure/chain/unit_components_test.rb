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
end
