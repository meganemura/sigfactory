# frozen_string_literal: true

require "minitest/autorun"
require_relative "private_inputs"

class PrivateInputsTest < Minitest::Test
  def test_omission_can_remove_multiple_private_inputs
    rows = {a: Set[1,2,3],b: Set[4],c: Set[5,6]}
    assert_equal [3,2,6,3], Chain::PrivateInputs.floor(rows,1)
    assert_equal [3,0,6,0], Chain::PrivateInputs.floor(rows,4)
    assert_raises(ArgumentError) { Chain::PrivateInputs.floor(rows,-1) }
  end
end
