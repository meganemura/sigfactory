# frozen_string_literal: true

require "minitest/autorun"
require_relative "fixed_widening"

class FixedWideningTest < Minitest::Test
  include FixedWidening

  def test_against_individual_edits
    [2, 3].each do |k|
      memo = {}
      (0..15).to_a.repeated_combination(4).to_a.reverse_each do |rows|
        if rows.reduce(:&) != 0
          best = nil
        elsif rows.combination(k).all? { |group| group.reduce(:&) != 0 }
          best = 0
        else
          steps = []
          SupportFamilies.widen(rows, 4) { |w| steps << memo.fetch(w.sort) }
          best = steps.compact.min&.succ
        end
        memo[rows] = best
        assert_equal [best], [distance(rows, 4, k)]
        assert_equal !best.nil?, feasible?(rows, 4, k)
      end
    end
  end

  def test_fixed_rows
    assert_equal 2, distance([0, 3, 5, 6], 4, 2)
    assert_nil distance([0, 0, 15, 15], 4, 2)
    assert_equal({ 0 => 91, 1 => 414, 2 => 585, 3 => 349, 4 => 96, 5 => 11,
                   strict: 838, max_gap: 2, alternative: 274, lost: 236, kept: 292 }, measure)
  end
end
