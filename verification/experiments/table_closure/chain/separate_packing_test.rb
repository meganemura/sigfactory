# frozen_string_literal: true

require "minitest/autorun"
require_relative "separate_packing"

class SeparatePackingTest < Minitest::Test
  def test_remainders_are_not_shared
    inputs = [[0, :slot, 1], [0, :slot, 2], [0, :external, 1], [1, :external, 2], [1, :review, 1]]
    [false, true].each do |local|
      count = Chain::SeparatePacking.cost(inputs, :slot, 3, local: local) { _1[1] }
      assert_equal(local ? 5 : 4, count)
    end
  end
end
