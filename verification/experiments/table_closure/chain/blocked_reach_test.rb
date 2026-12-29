# frozen_string_literal: true

require "minitest/autorun"
require_relative "blocked_reach"

class BlockedReachTest < Minitest::Test
  def test_distinct_roots_shared_descendants_cycles_and_app_scope
    graph = Chain::Graph.new
    %i[receiver receiver].each { graph.add("p", :input, stop: _1) }
    %i[receiver local_binding].each { graph.add("v", :write, stop: _1) }
    %w[p v b].each { graph.add("a", :read, source: _1) }
    graph.add("b", :read, source: "a")
    graph.add("c", :read, source: "c")
    rows = Chain::BlockedReach.groups([graph, graph])
    assert_equal Set[[0,"p"], [1,"p"]], rows[:receiver].first
    assert_equal [2,4], rows[:multiple].map(&:size)
    assert_equal [4,4], rows[:all].map(&:size)
  end
end
