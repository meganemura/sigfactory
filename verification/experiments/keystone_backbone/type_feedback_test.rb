# frozen_string_literal: true

require "minitest/autorun"
require_relative "type_feedback"
require_relative "fixed_widening"
require_relative "shared_width"

class TypeFeedbackTest < Minitest::Test
  include TypeFeedback

  def test_counts
    assert_equal({ alternative: 1369, forward: 1986, extra: 12, lost: 36, empty: 729 }, measure(2))
    assert_equal({ alternative: 161542, forward: 79677, extra: 1242, lost: 7452,
                   feedback: 378, kept: 540, empty: 19683, masked: 12 }, measure(3))
  end

  def test_binary_distance_with_restricted_integer
    (1..15).each do |valid|
      memo = {}
      (0..15).to_a.repeated_combination(3).to_a.reverse_each do |rows|
        next unless rows.reduce(:&).zero?
        local, inputs = SharedWidth.propagate(rows.map { |r| [r, valid] }, 2, 15)
        assert_equal valid, inputs
        steps = []
        SupportFamilies.widen(rows, 4) { |w| steps << memo[w.sort] }
        best = local == 3 ? 0 : steps.compact.min&.succ
        memo[rows] = best
        restricted = rows.map { |r| r & valid }
        active = (0..3).select { |i| valid[i] == 1 }
        packed = restricted.map { |r| active.each_with_index.sum { |h, i| r[h] << i } }
        assert_equal [best], [FixedWidening.distance(packed, active.size, 2)]
      end
    end
  end

  def test_cyclic_feedback
    (2..7).each do |k|
      indices = (0..k).to_a
      matrix = indices.map { |t| indices.map { |h| (t + h) % (k + 1) } }
      matrix[0][0] = nil
      assert_equal [indices, indices], propagate(matrix, k)
      assert_equal [[0], [0]], propagate(matrix.take(k), k)
    end
  end
end
