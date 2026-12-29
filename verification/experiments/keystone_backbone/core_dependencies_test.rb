# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_dependencies"

class CoreDependenciesTest < Minitest::Test
  include CoreDependencies

  def propagate(rows)
    types = rows.each_index.to_a
    inputs = rows.first.each_index.to_a
    loop do
      before = [types.size, inputs.size]
      COLORS.each do |pair|
        types.reject! { |i| inputs.none? { |j| rows[i][j] & pair != 0 } }
        inputs.reject! { |j| types.none? { |i| rows[i][j] & pair != 0 } }
      end
      return [types, inputs] if before == [types.size, inputs.size]
    end
  end

  def test_witness
    assert_equal 1, WITNESS.flatten.count(7)
    assert_equal [(0..13).to_a, (0..9).to_a], propagate(WITNESS)
    (1..13).each do |i|
      assert_equal [[0], [0]], propagate(WITNESS.take(i) + WITNESS.drop(i + 1))
    end
    assert CoreBound.minimal?(WITNESS)
  end

  def test_positive_template
    base = WITNESS.first.drop(1)
    slots = base.each_index.flat_map { |j| (COLORS - [base[j]]).map { |b| [j, b] } }
    private_slots = WITNESS.drop(1).map do |row|
      slots.find { |j, b| row[j + 1] == b && WITNESS.count { |r| r[j + 1] == b } == 1 }
    end
    free = slots - private_slots
    assert_equal 5, free.size
    assert possible?(patterns(base, slots, free), (0..8).to_a, (1 << 18) - 1)
  end

  def test_exclusions
    [202, 514, 1095].each_with_index do |total, i|
      assert_equal({ templates: total }, measure(9, i + 2))
    end
  end
end
