# frozen_string_literal: true

require "minitest/autorun"
require_relative "selector_limits"

class SelectorLimitsTest < Minitest::Test
  def test_orphan_gate_cannot_look_like_indexing
    graph = Chain::Graph.new
    graph.add("m:a",:return,source:"review")
    rows = Chain::SelectorLimits.rows([nil]*5 + [{}],[graph,["m:a"],nil,Set["review"]],nil)
    assert_equal [[[:unknown,nil,:unmapped,false]]],rows
  end
end
