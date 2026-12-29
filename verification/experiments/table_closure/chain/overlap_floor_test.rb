# frozen_string_literal: true

require "minitest/autorun"
require_relative "overlap_floor"

class OverlapFloorTest < Minitest::Test
  def test_width_bound
    assert_equal 0,Chain::OverlapFloor.minimum([1,5,2],0)
    assert_equal 2,Chain::OverlapFloor.minimum([1,5,2],7)
    assert_equal Float::INFINITY,Chain::OverlapFloor.minimum([1,5,2],9)
  end
end
