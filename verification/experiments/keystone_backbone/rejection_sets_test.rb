# frozen_string_literal: true

require "minitest/autorun"
require_relative "rejection_sets"

class RejectionSetsTest < Minitest::Test
  include RejectionSets

  def local(matrix, m)
    rows = [0, 1, 2]
    cols = rows.dup
    loop do
      before = [rows.size, cols.size]
      (0...m).to_a.combination(2) do |a, b|
        pair = (1 << a) | (1 << b)
        rows.reject! { |i| cols.none? { |j| (matrix[i][j] & pair).zero? } }
        cols.reject! { |j| rows.none? { |i| (matrix[i][j] & pair).zero? } }
      end
      return rows if before == [rows.size, cols.size]
    end
  end

  def test_line_condition
    [3, 4].each do |m|
      (1...(1 << m)).to_a.repeated_permutation(3) do |line|
        supported = (0...m).to_a.combination(2).all? do |a, b|
          line.any? { |v| v[a].zero? && v[b].zero? }
        end
        assert_equal supported, disjoint?(line)
      end
    end
  end

  def test_feedback_edits
    [3, 4].each do |m|
      index = 0
      misses(m).each do |matrix|
        next if matrix.first.all?(&:zero?)
        index += 1
        next if m == 4 && index % 101 != 0
        assert_equal [0, 1, 2], local(matrix, m)
        matrix.each_with_index do |row, i|
          row.each_with_index do |v, j|
            next if v.zero?
            m.times do |bit|
              next if v[bit] == 1
              edited = matrix.map(&:dup)
              edited[i][j] |= 1 << bit
              assert_equal collisions(matrix, i, j)[bit] == 1, local(edited, m) == [0]
            end
          end
        end
      end
    end
  end

  def test_control
    assert_equal({ empty: 40353607, alternative: 34216078, extra: 12618,
                   kept: 48168, lost: 54540, feedback: 378, fixed: 5616,
                   persists: 0, forward: 59635425 }, measure(3))
  end
end
