# frozen_string_literal: true

require "minitest/autorun"
require_relative "slot_flow"

class SlotFlowTest < Minitest::Test
  def test_complete_inputs_only
    graph = Chain::Graph.new
    graph.add("m:b",:return,source:"v:a")
    graph.add("v:a",:write,literal:"true")
    graph.add("v:a",:write,literal:"nil")
    assert_equal Set["TrueClass","NilClass"], Chain::SlotFlow.solve(graph)["m:b"]
    graph.add("v:a",:write,source:"p:external")
    assert_empty Chain::SlotFlow.solve(graph)
  end

  def test_no_bootstrap_or_conversion
    graph = Chain::Graph.new
    graph.add("m:a",:return,source:"m:a")
    graph.add("m:a",:return,literal:"true")
    graph.add("m:b",:return,literal:"::String",requires:[:normal_to_s])
    graph.add("m:c",:return,literal:"true",message:"test")
    assert_empty Chain::SlotFlow.solve(graph)
  end
end
