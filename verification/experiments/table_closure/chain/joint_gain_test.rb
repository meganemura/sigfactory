# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_gain"

class JointGainTest < Minitest::Test
  def test_joint_is_distinct_from_total_and_mandatory
    rows = { a: [Set[:x, :y], Set[:z]], b: [Set[:x, :y, :w]], c: [Set[:x]], x: [Set[:y]] }
    assert_equal [2, 2, 1, 2, 1], Chain::JointGain.measure(rows, Set[:x, :y])
  end
end
