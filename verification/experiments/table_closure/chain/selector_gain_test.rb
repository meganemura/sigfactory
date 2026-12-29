# frozen_string_literal: true

require "minitest/autorun"
require_relative "selector_gain"

class SelectorGainTest < Minitest::Test
  def test_strict_gain_over_every_individual_selector
    assert_equal :unused,Chain::SelectorGain.classify([])
    assert_equal :empty,Chain::SelectorGain.classify([1,2])
    assert_equal :single,Chain::SelectorGain.classify([1,3])
    assert_equal :unchanged,Chain::SelectorGain.classify([3,7])
    assert_equal :joint_single,Chain::SelectorGain.classify([3,5])
    assert_equal :narrower,Chain::SelectorGain.classify([7,11])
  end
end
