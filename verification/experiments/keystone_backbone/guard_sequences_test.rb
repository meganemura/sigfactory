# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_sequences"

class GuardSequencesTest < Minitest::Test
  include GuardSequences

  def test_counts
    binary = measure(2, 2)
    assert_equal [24506, 0, 7569, 21603, 0, 7716],
      binary.values_at(:forward, :extra, :alternative, :empty, :masked_empty, :type_only_loss)
    ternary = measure(3, 1)
    assert_equal [74822, 1308, 28561, 71017, 912, 25680],
      ternary.values_at(:forward, :extra, :alternative, :empty, :masked_empty, :type_only_loss)
    assert_equal [192, 672, 444], (3..5).map { ternary[[:rows, _1]] }
    assert_equal [1056, 1308], ternary.values_at(:kept, :lost)
  end

  def test_minimal_and_higher_order
    (2..6).each do |n|
      rows = (0...n).map { |i| [i, :string] } + [[n, :integer]]
      box = GuardProjection.rectangle(rows)
      guards = (0...n).map { |i| box - [[i, :string]] }
      guards.combination(n - 1) do |shorter|
        assert reusable?(rows, box, shorter)
      end
      refute reusable?(rows, box, guards)
      assert_equal [:integer], GuardProjection.labels(rows, guards.reduce(:&))
      assert_equal [:integer, :string], GuardProjection.labels(box, guards.reduce(:&))
      assert reusable?(rows + [[n, :string]], box, guards)
    end
  end

  def test_witnesses_against_enumeration
    universe = [0, 1, 2].product([0, 1])
    tables = subsets(universe)
    tables.each do |rows|
      box = GuardProjection.rectangle(rows)
      exact_guards = tables.select { GuardProjection.labels(rows, _1) == GuardProjection.labels(box, _1) }
      exact_guards.combination(2) do |g, h|
        expected = GuardProjection.labels(rows, g & h) == GuardProjection.labels(box, g & h)
        assert_equal expected, reusable?(rows, box, [g, h])
      end
      guards = [[0, 1], [1, 2], [0, 2]].map { |states| universe.select { states.include?(_1.first) } }
      summary = maximal(signatures(rows, guards))
      subsets([0, 1, 2]).each do |selected|
        accepted = selected.reduce(universe) { |remaining, i| remaining & guards[i] }
        labels = summary.filter_map { |t, tests| t if (selected - tests).empty? }.uniq.sort
        assert_equal GuardProjection.labels(rows, accepted), labels
      end
    end
  end
end
