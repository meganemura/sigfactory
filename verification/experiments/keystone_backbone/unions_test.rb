# frozen_string_literal: true

require "minitest/autorun"
require_relative "unions"

class UnionsTest < Minitest::Test
  def test_cycle_saturation
    graph = Chain::Graph.new
    graph.add("x", :return, source: "x")
    graph.add("x", :return, literal: "A")
    graph.add("x", :return, literal: "B")
    graph.add("y", :return, source: "x")
    [Set["A", "B"], Set["A", "B", "C"]].each do |domain|
      sets = domain.to_a.then { |a| (0..a.size).flat_map { |n| a.combination(n).map(&:to_set) } }
      models = sets.product(sets).select { |x, y| x == (x | %w[A B]) && y == x }
      assert_equal domain.size - 1, models.size
      Unions.classify(graph, domain).each_value do |label, lower|
        assert_equal models.one? ? :extra : :alternative, label
        assert_equal Set["A", "B"], lower
      end
    end
  end
end
