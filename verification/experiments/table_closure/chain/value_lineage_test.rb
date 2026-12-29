# frozen_string_literal: true

require "minitest/autorun"
require_relative "value_lineage"

class ValueLineageTest < Minitest::Test
  def test_one_label_per_target_without_fusing_equal_literals
    graph = Chain::Graph.new
    2.times { graph.add("branch",:return,literal: "nil") }
    graph.add("checked",:return,source: "m:source")
    graph.add("checked",:gate,source: "review")
    graph.add("other",:write,source: "p:value")
    graph.add("root",:return,literal: "::Shop",requires: [:ordinary_new])
    row = [graph,graph.rows.keys + ["missing","m:Shop#initialize"],[],Set["review"],["missing"]]
    assert_equal [[:join],[:unknown,:review],[:forward,"p:value"],[:constructor],[:unknown,:missing]],
                 Chain::ValueLineage.groups(row,{}).values
  end
end
