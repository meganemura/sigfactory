# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_width"

class GuardWidthTest < Minitest::Test
  def test_union_is_not_a_source
    graph = Chain::Graph.new
    graph.add("a",:return,literal:"::String")
    graph.add("a",:return,literal:"::Integer")
    graph.add("b",:return,source:"a")
    graph.add("c",:return,stop: :outside)
    row = [graph,graph.rows.keys,Set.new,Set.new,[]]
    assert_empty Chain::GuardTable.new(row).solve.values
    assert_equal %w[a b],Chain::GuardTable.new(row).solve(max_classes:2).values.keys
  end
end
