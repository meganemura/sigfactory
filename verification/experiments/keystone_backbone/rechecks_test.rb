# frozen_string_literal: true

require "minitest/autorun"
require_relative "rechecks"

class RechecksTest < Minitest::Test
  STATES = [0, 1].freeze
  TYPES = %w[::String ::Integer].freeze
  ALL = STATES.product(STATES).freeze
  KEEP = [[0, 0], [1, 1]].freeze

  def subsets(rows)
    (0..rows.size).flat_map { |size| rows.combination(size).to_a }
  end

  def test_triangle
    guards = subsets(STATES.product(TYPES))
    counts = Hash.new(0)
    guards.product(subsets(ALL), guards).each do |first, change, second|
      models = ALL.product(TYPES).select do |(x, y), t|
        first.include?([x, t]) && change.include?([x, y]) && second.include?([y, t])
      end
      expected = models.map(&:last).uniq.sort
      local = Rechecks.filter(first, change, second)
      assert_equal expected, Rechecks.results(first, change, second).sort
      kind, type = Rechecks.classify(first, change, second)
      counts[kind] += 1
      counts[[:keep, kind]] += 1 if change.sort == KEEP
      counts[[:any, kind]] += 1 if change.size == 4
      assert_equal expected.size == 1 && local.size == 2, kind == :extra
      if change == KEEP
        assert_equal expected, (first & second).map(&:last).uniq.sort
      end
      next unless kind == :extra
      counts[[:transition_size, change.size]] += 1
      counts[:one_model] += 1 if models.size == 1
      excluded = (TYPES - [type]).first
      left = first.select { _2 == excluded }.map(&:first)
      right = second.select { _2 == excluded }.map(&:first)
      forbidden = left.product(right)
      assert_empty forbidden & change
      refute_empty forbidden
      (ALL - change).each do |edge|
        alternative = Rechecks.classify(first, change + [edge], second).first == :alternative
        assert_equal forbidden.include?(edge), alternative
      end

      assert_equal [type], expected
      assert_equal [:alternative], Rechecks.classify(first, ALL, second)
      assert_equal [:extra, type], Rechecks.classify(first + [[0, "::Fresh"]], change, second)
      counts[:preserving_edge] += 1 if (ALL - change).any? do |edge|
        Rechecks.classify(first, change + [edge], second) == [:extra, type]
      end
    end
    assert_equal [1698, 56, 643, 1699], counts.values_at(:forward, :extra, :alternative, :empty)
    assert_equal [24, 32, 24], counts.values_at([:transition_size, 2], [:transition_size, 3], :preserving_edge)
  end

  def test_two_states_vary_but_type_does_not
    a, b = TYPES
    first = [[0, a], [1, a], [0, b]]
    second = [[0, a], [1, a], [1, b]]
    transition = ALL - [[0, 1]]
    assert_equal [:extra, a], Rechecks.classify(first, transition, second)
    assert_equal TYPES, Rechecks.filter(first, transition, second)
    assert_equal [:alternative], Rechecks.classify(first, ALL, second)
    assert_equal [:alternative], Rechecks.classify(first + [[1, b]], transition, second)
    assert_equal [:alternative], Rechecks.classify(first, transition, second + [[0, b]])
  end

  def test_snapshot
    a, b = TYPES
    first = [[0, a], [0, b], [1, a]]
    second = [[0, a], [1, b]]
    assert_equal [:extra, a], Rechecks.classify(first, KEEP, second)
    assert_equal [[0, a]], first & second
    assert_equal [:alternative], Rechecks.classify(first, KEEP + [[0, 1]], second)
  end
end
