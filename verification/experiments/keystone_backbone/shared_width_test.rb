# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_width"

class SharedWidthTest < Minitest::Test
  include SharedWidth

  def test_three_tables
    assert_equal({ empty: 2401, forward: 1326, alternative: 225, masked: 48,
                   extra: 144, lost: 228, kept: 120 }, measure(2, 1))
    assert_equal({ empty: 2401, forward: 1470, alternative: 225 }, measure(2, 2))
    assert_equal({ empty: 117649, forward: 93158, alternative: 28561, masked: 6468,
                   extra: 22776, lost: 44226, kept: 52092 }, measure(3, 1))
    assert_equal({ empty: 117649, forward: 115922, alternative: 28561,
                   extra: 12, lost: 36 }, measure(3, 2))
  end

  def test_tight_examples
    (2..10).each do |n|
      all = (1 << n) - 1
      tables = n.times.map { |i| [all ^ (1 << i), all] }
      (1...n).each { |k| assert_equal [3, all], propagate(tables, k, all) }
      assert_equal [2, all], propagate(tables, n, all)
    end
  end

  def test_intervals_and_arbitrary_surviving_inputs
    n = 5
    all = (1 << n) - 1
    intervals = [0] + (1..n).flat_map do |length|
      (0..n - length).map { |start| ((1 << length) - 1) << start }
    end
    intervals.repeated_combination(3) do |sets|
      next unless sets.reduce(:&).zero?
      (1..all).each do |survivors|
        tables = sets.map { |s| [s, survivors] }
        assert_equal [2, survivors], propagate(tables, 2, all)
      end
    end
  end
end
