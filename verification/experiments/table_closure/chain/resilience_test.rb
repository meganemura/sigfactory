# frozen_string_literal: true

require "minitest/autorun"
require_relative "resilience"

class ResilienceTest < Minitest::Test
  def test_triangle
    assert_equal [2, false], Chain::Resilience.score([3, 5, 9], 1, 4)
    assert_equal [2, true], Chain::Resilience.score([3, 5, 3, 5], 1, 4)
  end

  def test_exhaustive_deletions
    [1, 3, 5, 7].repeated_permutation(4) do |masks|
      next unless masks.reduce(:&) == 1
      ids = masks.each_index.to_a
      width = (0..4).find do |n|
        ids.combination(n).any? { |drop| masks.values_at(*(ids - drop)).reduce(7, :&) != 1 }
      end
      assert_equal width, Chain::Resilience.score(masks, 1, 3).first
    end
  end
end
