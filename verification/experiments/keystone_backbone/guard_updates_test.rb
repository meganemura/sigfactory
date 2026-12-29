# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_updates"

class GuardUpdatesTest < Minitest::Test
  include GuardUpdates

  def test_total_updates
    assert_equal 9, TOTAL.size
    assert_equal({ empty: 1911, forward: 1162, alternative: 225, split_extra: 60 }, measure(:identity))
    assert_equal({ empty: 16625, forward: 10954, alternative: 2019, masked: 114,
                   extra: 84, kept: 36, lost: 84, split_extra: 224 }, measure(:stale))
    assert_equal({ empty: 16831, forward: 11826, alternative: 2579, split_extra: 264 }, measure(:timed))
  end

  def test_hidden_update_breaks_timed_rule
    fibers = [GuardProjection::CHECK, [[1, 0]]]
    updates = [[[0, 1], [1, 1]], [[0, 0], [1, 0]]]
    real = paths(fibers, updates)
    broad = paths(fibers.map { GuardProjection.rectangle(_1) }, updates)
    all = GuardProjection::PAIRS
    guard = all - [[0, 0]]
    [real, broad].each do |set|
      assert_equal [0, 1], labels(set, guard, all)
      assert_equal [0, 1], labels(set, all, guard)
    end
    assert_equal [1], labels(real, guard, guard)
    assert_equal [0, 1], labels(broad, guard, guard)
  end

  def test_all_nested_binary_graphs
    subsets = [[], [0], [1], [0, 1]]
    GuardProjection::TABLES.product(GuardProjection::TABLES).each do |real, broad|
      next unless (real - broad).empty?
      safe = subsets.product(subsets).all? do |left, right|
        answers = [real, broad].map do |edges|
          [edges.any? { |x, _| left.include?(x) },
           edges.any? { |_, y| right.include?(y) },
           edges.any? { |x, y| left.include?(x) && right.include?(y) }]
        end
        a, b = answers
        a.take(2) != b.take(2) || a.last == b.last
      end
      assert_equal safe, composable?(real, broad)
    end
  end
end
