# frozen_string_literal: true

require "minitest/autorun"
require_relative "support_families"
require_relative "shared_width"

class SupportFamiliesTest < Minitest::Test
  include SupportFamilies

  def test_restrictions_and_local_support
    (0..15).to_a.combination(4) do |sets|
      robust = true
      (1..15).each do |domain|
        robust = false unless helly?(sets, domain)
        local, = SharedWidth.propagate(sets.map { |s| [s, domain] }, 2, domain)
        expected = sets.combination(2).all? { |a, b| (a & b & domain) != 0 }
        assert_equal expected, local == 3
      end
      assert_equal robust, !triangle?(sets)
      refute interval?(sets, 4) unless robust
    end
  end

  def test_distance_by_single_entry_steps
    memo = {}
    (0..15).to_a.repeated_combination(4).to_a.reverse_each do |sets|
      steps = []
      widen(sets, 4) { |w| steps << memo.fetch(w.sort) }
      best = triangle?(sets) ? 0 : steps.compact.min&.succ
      assert_equal [best], [distance(sets, 4)]
      memo[sets] = best
    end
  end

  def test_counts
    assert_equal({ interval: 1490, robust_other: 51, fragile: 36, unsafe: 243,
                   created: 1272, forward: 24881, extra: 203, alternative: 2216,
                   lost: 524, kept: 612 }, measure(4, 4))
  end
end
