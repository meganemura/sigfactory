# frozen_string_literal: true

require "minitest/autorun"
require_relative "type_cores"

class TypeCoresTest < Minitest::Test
  include TypeCores

  def survives?(rows, pool)
    types = [0] + pool
    inputs = rows.first.each_index.to_a
    loop do
      before = [types.size, inputs.size]
      BITS.each do |bit|
        types.reject! { |i| inputs.none? { |j| (rows[i][j] & bit) != 0 } }
        inputs.reject! { |j| types.none? { |i| (rows[i][j] & bit) != 0 } }
      end
      return types.size > 1 if before == [types.size, inputs.size]
    end
  end

  def test_all_subsets
    (PERMS + [[1, 1, 1]]).repeated_combination(4) do |pool|
      BITS.repeated_permutation(2) do |tail|
        rows = [[7] + tail] + pool
        family = cores(rows)
        (0..4).each do |n|
          [1, 2, 3, 4].combination(n) do |subset|
            assert_equal family.any? { |c| (c - subset).empty? }, survives?(rows, subset)
          end
        end
      end
    end
  end

  def test_counts
    assert_equal({ forward: 175599, extra: 1548, 2 => 1404, 3 => 144,
                   lost: 13932, kept: 3096 }, measure(4))
    assert_equal({ forward: 4695903, extra: 87066, 2 => 73026, 3 => 13968, 4 => 72,
                   mixed: 432, disjoint: 54, lost: 1044792, kept: 174132 }, measure(5))
  end

  def test_unbounded_connected_example
    (3..12).each do |n|
      rows = Array.new(n + 1) { Array.new(n + 1, 1) }
      rows[0][0] = 7
      n.times do |i|
        BITS.each_with_index { |bit, d| rows[i + 1][1 + (i + d) % n] = bit }
      end
      pool = (1..n).to_a
      assert survives?(rows, pool)
      pool.each { |i| refute survives?(rows, pool - [i]) }
    end
  end
end
