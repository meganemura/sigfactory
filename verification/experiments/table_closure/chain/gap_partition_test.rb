# frozen_string_literal: true

require "minitest/autorun"
require_relative "gap_partition"

class GapPartitionTest < Minitest::Test
  def test_relaxing_stop_keeps_review_and_contract
    graph = Chain::Graph.new
    %w[r c x].each { |k| graph.add(k,:outside,stop: :outside) }
    graph.add("x",:gate,source:"r")
    graph.add("x",:return,source:"c")
    graph.add("loop",:return,source:"loop")
    row = [graph,%w[x loop],Set["c"],Set["r"],Set.new]
    groups = Chain::GapPartition.partition(row,Set.new)
    assert_equal Set["x"],groups[%i[review external stop]]
    assert_equal Set["loop"],groups[:cycle_or_other]
    assert_equal Set["x"],Chain::GapPartition.partition(row,Set["r"])[%i[external stop]]
  end
end
