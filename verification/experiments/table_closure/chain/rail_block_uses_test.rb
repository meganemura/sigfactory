# frozen_string_literal: true

require "minitest/autorun"
require_relative "rail_block_uses"

class RailBlockUsesTest < Minitest::Test
  def test_last_statement_may_supply_a_value
    tree = Prism.parse("notify; price").value
    result = Chain::RailBlockUses.syntax(tree,%w[Shop#notify Shop#price Shop#unknown].map { |key| "m:::#{key}" })
    assert_equal %i[discard possible_use absent],result.keys
  end

  def test_gates_and_other_inputs_remain
    graph = Chain::Graph.new
    %w[a b c].each { |id| graph.add(id,:return,stop: :complex_call) }
    graph.add("check",:review,stop: :outside)
    graph.add("b",:gate,source:"check")
    graph.add("copy",:return,source:"a")
    graph.add("call",:return,source:"a",requires:[:free_result])
    graph.add("call",:return,source:"b")
    groups = Chain::RailBlockUses.audit(graph,graph.rows.keys.to_set,Set["a","b","c"],Set["c"])
    assert_equal Set["a"],groups[:both]
    assert_equal Set["c"],groups[:no_user]
    assert_equal Set["a"],groups[:direct]
    assert_equal Set["b"],groups[:pending]
    assert_equal Set["copy"],groups[:extra]
  end
end
