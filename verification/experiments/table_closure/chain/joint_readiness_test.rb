# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_readiness"

class JointReadinessTest < Minitest::Test
  def test_split_matches_direct_enumeration
    keys = (0..8).to_a
    rng = Random.new(109)
    10.times do
      primary = keys.to_h { |x| [x + 10, [Set[x, 0]]] }
      secondary = keys.to_h do |x|
        [x, Array.new(2) { (keys - [x]).sample(2, random: rng).to_set }]
      end
      joint = Chain::JointReadiness.new(primary, secondary)
      result = joint.ranges
      seen = []
      (0..keys.size).each do |k|
        keys.combination(k) do |xs|
          seen << [[joint.score(primary, xs.to_set), -k], joint.score(secondary, xs.to_set)]
        end
        best = seen.map(&:first).max
        expected = seen.select { _1.first == best }.map(&:last).minmax
        assert_equal [best.first, *expected], result[k].deconstruct
      end
    end
  end

  def test_plateau_does_not_buy_extra_checks
    f = Chain::Frontier.new
    f.ways[:a] = [Set[:x, :y]]
    assert_empty f.curves.last[1]
    joint = Chain::JointReadiness.new({ a: [Set[:x]] }, { b: [Set[:y]] })
    assert_equal [1, 0, 0], joint.ranges.last.deconstruct
  end
end
