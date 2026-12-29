# frozen_string_literal: true

require "minitest/autorun"
require_relative "path_triples"

class PathTriplesTest < Minitest::Test
  include PathTriples

  def test_majority_and_two_context_cover
    TABLES.each do |rows|
      closure = rows.combination(3).map { |triple| triple.transpose.map { _1.sort[1] } }
      assert_equal (rows | closure).sort, PathTriples.join(rows, PAIRS)
      contexts = rows.group_by(&:first).values
      assert_equal rows, contexts.flat_map { PathTriples.join(_1, CHAIN) }
      (PATHS - rows).each do |path|
        unchanged = PAIRS.all? do |i, j|
          rows.any? { |r| r[i] == path[i] && r[j] == path[j] }
        end
        assert_equal unchanged, closure.include?(path)
      end
    end
  end

  def test_counts
    assert_equal({ changed: 156, forward: 196608, extra: 65536, alternative: 131072,
                   empty: 131072, masked: 57344, minimum: 2, lost: 65536, kept: 163840 },
                 measure(CHAIN))
    assert_equal({ changed: 90, forward: 229376, extra: 32768, alternative: 131072,
                   empty: 131072, masked: 30720, minimum: 3, lost: 32768, kept: 65536 },
                 measure(PAIRS))
  end
end
