# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_projection"

class GuardProjectionTest < Minitest::Test
  include GuardProjection

  def subsets(items)
    (0..items.size).flat_map { |n| items.combination(n).to_a }
  end

  def check_summaries(tables, arity)
    groups = tables.repeated_permutation(arity).group_by { |group| group.map { rectangle(_1) } }
    groups.each do |summary, choices|
      tables.each do |guard|
        actual = choices.map { |group| labels(group.flatten(1), guard) }.uniq
        possible = labels(summary.flatten(1), guard)
        assert_equal actual.reduce(:&), forced(summary, guard)
        assert_equal actual.reduce(:|).sort, possible
        assert_equal actual.sort, subsets(possible).select { realizable?(summary, guard, _1) }.sort
      end
    end
  end

  def test_all_guards
    check_summaries(TABLES, 2)
    check_summaries(subsets([0, 1].product([0, 1, 2])), 1)
  end

  def test_guards_and_extensions
    stats = measure
    assert_equal [54, 42, 144, 16], stats.values_at(:forward, :extra, :alternative, :empty)
    assert_equal [207, 169, 158, 100], stats.values_at(:fixed_guard, :each_guard, :all_guards, :each_rectangular)
    assert_equal [76, 84], stats.values_at(:kept, :lost)
    assert_equal [19, 7], summaries.values_at(:ambiguous, :different_singletons)
  end

  def test_indistinguishable
    left = [[0, 1], [1, 0], [0, 0]]
    right = [[0, 1], [1, 0], [1, 1]]
    assert_equal rectangle(left), rectangle(right)
    assert_equal [0], labels(left, CHECK)
    assert_equal [1], labels(right, CHECK)
    assert_equal [0, 1], labels(rectangle(left), CHECK)
  end

  def test_no_forced_label_but_nonempty
    guard = [[0, 0], [0, 1]]
    assert_empty forced([PAIRS], guard)
    refute realizable?([PAIRS], guard, [])
    assert realizable?([PAIRS], guard, [0])
    assert realizable?([PAIRS], guard, [1])
  end
end
