# frozen_string_literal: true

require "minitest/autorun"
require_relative "short_guard"

class ShortGuardTest < Minitest::Test
  def test_branch_specific_left_and_unresolved_right
    graph = Chain::Graph.new
    graph.add("x",:return,literal: "bool")
    graph.add("a",:return,source: "x",requires: [:keep_falsey])
    graph.add("b",:return,source: "x",requires: [:keep_truthy])
    graph.add("b",:return,literal: "nil",requires: [:keep_truthy])
    graph.add("b",:return,stop: :receiver)
    row = [graph,%w[x a b],Set[],Set[],Set[]]
    table = Chain::ShortGuard.new(row).solve
    assert_equal Set["false"], table.values["a"]
    assert_equal Set["true"], table.values["b"]
    assert_equal ["b"], table.guards
    assert_empty Chain::ShortGuard.filter(Set["bool"],%i[keep_falsey keep_truthy])
  end
end
