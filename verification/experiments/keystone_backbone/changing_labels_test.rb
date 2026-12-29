# frozen_string_literal: true

require "minitest/autorun"
require_relative "changing_labels"

class ChangingLabelsTest < Minitest::Test
  include ChangingLabels

  def test_all_callbacks
    assert_equal [46, 114, 32, 64, 26], deterministic.values_at(:forward, :extra, :alternative, :empty, :pair_loss)
    totals = measure
    assert_equal [1016, 23560, 36864, 4096], totals.values_at(:forward, :extra, :alternative, :empty)
    assert_equal [23560, 15168, 2688], %i[separate pairs triples].map { totals[[:extra, _1]] }
    assert_equal 184, totals[[:forward, :separate]]
    assert_equal [47120, 154000], totals.values_at(:lost, :kept)
    assert_equal 15752, totals[:changes]
  end

  def test_minimal_ambiguity
    missing = [1, 1, 1, 1]
    neighbors = (0..3).map { |i| missing.dup.tap { _1[i] = 0 } }
    rows = neighbors + [[1, 1, 0, 0]]
    assert_equal [0], exact(rows)
    assert_equal [0, 1], local(rows)
    assert_equal [0, 1], projected(rows, TRIPLES)
    TRIPLES.each do |scope|
      summarize = ->(table) { table.map { _1.values_at(*scope) }.uniq.sort }
      assert_equal summarize.call(rows), summarize.call(rows + [missing])
    end
    assert_equal [0, 1], exact(rows + [missing])
    neighbors.each { |row| assert_equal [0], projected(rows - [row], TRIPLES) }
    (0..4).each do |size|
      UNIVERSE.combination(size) do |table|
        next unless exact(table).size == 1
        assert_equal exact(table), projected(table, TRIPLES)
      end
    end
  end

  def test_forward_on_pairs
    # Enumerate complete pairs at each end instead of independent values.
    before = [[0, 0], [1, 1]]
    after = [[0, 0], [1, 1]]
    (0..16).each do |size|
      UNIVERSE.combination(size) do |rows|
        query = before.product(after).select { |a, b| rows.include?(a + b) }
        reachable = rows.select { before.include?(_1.take(2)) }.map { _1.last(2) }
        assert_equal query.map { _1.last.last }.uniq.sort, exact(rows)
        assert_equal exact(rows), (reachable & after).map(&:last).sort
      end
    end
  end
end
