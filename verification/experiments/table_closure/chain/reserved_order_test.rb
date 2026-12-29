# frozen_string_literal: true

require "minitest/autorun"
require_relative "reserved_order"

class ReservedOrderTest < Minitest::Test
  def test_stop_before_forfeiting_a_protected_target
    f = Chain::ReservedOrder.new([], false)
    f.ways.merge!(a: [Set[:x, :y]], b: [Set[:a], Set[:x, :y]], c: [Set[:a], Set[:x, :y]])
    protected = f.protected_targets
    assert_equal Set[:a, :b, :c], protected
    seq = f.order(:full)
    assert_equal [:a], seq
    assert_equal [0, [:x, :y]], f.reserve(seq, protected, 0)
    assert_equal [1, [:a]], f.reserve(seq, protected, 1)
  end

  def test_cycle_does_not_create_a_guarantee
    f = Chain::ReservedOrder.new([], false)
    f.ways.merge!(a: [Set[:b]], b: [Set[:a]], c: [Set[:x]])
    assert_equal Set[:c], f.protected_targets
    _, seq = f.reserve(f.order(:full), f.protected_targets, 0)
    assert_equal 2, f.score(f.ways, seq.to_set)
  end
end
