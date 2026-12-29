# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_bound"

class CoreBoundTest < Minitest::Test
  include CoreBound

  def explicit(rows)
    inputs = rows.first.each_index.to_a
    types = rows.dup
    loop do
      before = [inputs.size, types.size]
      COLORS.each do |bit|
        inputs.select! { |j| types.any? { |r| (r[j] & bit) != 0 } }
        types.select! { |r| inputs.any? { |j| (r[j] & bit) != 0 } }
      end
      return types.size - 1 if before == [inputs.size, types.size]
    end
  end

  def test_constructed_families
    (2..7).each do |n|
      COLORS.repeated_permutation(n) do |base|
        rows = build(base)
        assert_equal explicit(rows), survivors(rows)
        next unless minimal?(rows)
        (1...rows.size).each do |i|
          assert_equal 0, explicit(rows.take(i) + rows.drop(i + 1))
        end
      end
    end
  end

  def test_extrema
    assert_equal [3, 6, 54, 90, 90, 0], (2..7).map { |n| measure(n)[:minimal] }
    rows = build([1, 1, 2, 2, 4, 4])
    assert minimal?(rows.map { |row| row + [1] })
  end
end
