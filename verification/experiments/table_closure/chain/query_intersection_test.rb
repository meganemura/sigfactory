# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_intersection"

class QueryIntersectionTest < Minitest::Test
  def test_minimum_against_all_subsets
    domain = { Shop: :association, Item: :association, Branch: :other }
    sets = (0..3).flat_map { domain.keys.combination(_1).map(&:to_set) }
    sets.repeated_permutation(3) do |constraints|
      expected = constraints.reduce(domain.keys.to_set, :&)
      minimum = (0..3).find do |n|
        constraints.combination(n).any? { _1.reduce(domain.keys.to_set, :&) == expected }
      end
      result, cost, singles = Chain::QueryIntersection.solve(domain, constraints)
      assert_equal domain.slice(*expected), result
      assert_equal minimum, cost
      assert_equal minimum == 1 ? constraints.count(expected) : 0, singles
    end
  end
end
