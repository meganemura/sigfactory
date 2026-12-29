# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_consumers"

class SingletonConsumersTest < Minitest::Test
  def test_intersection_and_unindexed_name
    masks = {"sell"=>3,"buy"=>6}
    assert_equal :few,Chain::SingletonConsumers.width(["sell"],masks)
    assert_equal :single,Chain::SingletonConsumers.width(%w[sell buy],masks)
    assert_equal :none,Chain::SingletonConsumers.width(%w[sell missing],masks)
    assert_equal :unused,Chain::SingletonConsumers.width([],masks)
  end
end
