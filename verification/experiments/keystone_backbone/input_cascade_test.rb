# frozen_string_literal: true

require "minitest/autorun"
require_relative "input_cascade"

class InputCascadeTest < Minitest::Test
  include InputCascade

  def propagate(cols)
    types = [0, 1, 2]
    inputs = cols.each_index.to_a
    loop do
      before = [types.size, inputs.size]
      SINGLE.each do |pair|
        types.reject! { |t| inputs.none? { |j| (cols[j][t] & pair) != 0 } }
        inputs.reject! { |j| types.none? { |t| (cols[j][t] & pair) != 0 } }
      end
      break if before == [types.size, inputs.size]
    end
    return :fixed if types == [0]
    inputs.any? { |j| cols[j].first != 7 } ? :feedback : :direct
  end

  def test_every_representative
    families do |cols, _|
      result = outcome(cols)
      assert_equal propagate(cols), result
      next unless result == :feedback
      edits(cols) { |edited| assert_equal propagate(edited), outcome(edited) }
    end
  end

  def test_counts
    counts = measure
    assert_equal 3 * (4**4 - 3**4) * 3**8, counts.values_at(:fixed, :direct, :feedback).sum
    assert_equal [3287601, 99144, 57780], counts.values_at(:fixed, :direct, :feedback)
    assert_equal [732672, 77760, 361584], [:fixed, :direct, :feedback].map { counts[[:edit, _1]] }
    assert_equal [1255392, 209304], counts.values_at(:lost, :kept)
  end
end
