# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_templates"
require_relative "core_bound"

class CoreTemplatesTest < Minitest::Test
  include CoreTemplates

  def test_eight_columns
    assert_equal({ total: 1200 }, screen(8, 2))
    result = screen(8, 3) do |base, free|
      assert_equal [3, 3, 2], COLORS.map { |b| base.count(b) }
      a = base[free.first.first]
      assert_equal 3, base.count(a)
      assert_equal base.each_index.select { |i| base[i] == a }, free.map(&:first)
      # The other triple must have three private A providers.
      b = COLORS.find { |v| v != a && base.count(v) == 3 }
      triple = base.each_index.select { |i| base[i] == b }
      triple.each do |j|
        slots = base.each_index.flat_map { |i| (COLORS - [base[i]]).map { |v| [i, v] } }
        losses = (slots - free).flat_map do |slot|
          options(base, slot, free).select { |p, q| ([p] + q.compact).any? { |mask| mask[j] == 1 } }
                                  .map { |_, q| [slot, q.map { |mask| mask && mask[j] }] }
        end
        assert_equal [[[j, a], [1, 1, 1]]], losses
      end
    end
    assert_equal({ total: 5600, loose: 232, remaining: 16 }, result)
  end

  def test_lower_bound_and_positive_control
    base = [1, 1, 2, 2, 4, 4]
    rows = CoreBound.build(base).map { |r| r + [1, 1] }
    assert CoreBound.minimal?(rows)
    patterns = base.each_index.flat_map { |j| (COLORS - [base[j]]).map { |b| options(base, [j, b], []) } }
    assert compatible?(patterns, 0, 6)
  end
end
