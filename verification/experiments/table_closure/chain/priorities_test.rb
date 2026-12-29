# frozen_string_literal: true

require "minitest/autorun"
require_relative "priorities"

class PrioritiesTest < Minitest::Test
  def test_weight_and_label_independence
    f = Chain::Priorities.new
    a, b, c = %w[a b c].map { [0, _1] }
    %w[m1 m2].each { f.ways[[0, _1]] = [Set[a]] }
    f.ways[[0, "p1"]] = [Set[b]]
    f.ways[[0, "v1"]] = [Set[c]]
    weights = { "m" => 1, "p" => 4, "v" => 4 }
    marked = Set[[0, "p1"]]
    states = f.weighted(marked, weights)
    assert_equal [21, 0, 1], states[1].deconstruct
    assert_equal [42, 1, 1], states[2].deconstruct
    assert_equal states.map(&:gain), f.weighted(Set.new, weights).map(&:gain)
    assert_equal f.curves.first, f.weighted(marked, weights.transform_values { 1 }).map { _1.gain % 5 }
  end
end
