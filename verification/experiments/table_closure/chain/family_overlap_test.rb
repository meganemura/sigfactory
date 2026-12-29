# frozen_string_literal: true

require "minitest/autorun"
require_relative "family_overlap"

class FamilyOverlapTest < Minitest::Test
  def test_diamond_counts_shared_stop_once_but_keeps_distinct_edges
    graph = Chain::Graph.new
    2.times { graph.add("input",:pass,stop: :unknown_value) }
    %w[left right].each do |id|
      graph.add(id,:return,source: "input")
      graph.add("result",:return,source: id)
    end
    graph.add("result",:gate,source: "review")
    graph.add("review",:review,stop: :outside)
    row = [graph,[],Set[],Set["review"]]
    expected = Set[[:reviews,"review"],[:entry,"input",0],[:entry,"input",1]]
    assert_equal expected, Chain::FamilyOverlap.inputs(row,"result",Set[])
    assert_equal Set[[:reviews,"review"]], Chain::FamilyOverlap.inputs(row,"result",Set["input"])
  end
end
