# frozen_string_literal: true

require "minitest/autorun"
require_relative "unseen_consumers"

class UnseenConsumersTest < Minitest::Test
  def test_distinct_users_and_stops
    graph = Chain::Graph.new
    %w[a b c d e].each { |key| graph.add(key,:arg,stop: :no_visible_call) }
    graph.add("x",:read,source: "b")
    graph.add("x",:read,stop: :outside)
    2.times { graph.add("y",:read,source: "c") }
    %w[y z].each { |key| graph.add(key,:read,source: "d") }
    row = [graph,graph.rows.keys,Set.new,Set.new,[]]
    assert_equal [[:unused,0],[:blocked,1],[:single,1],[:shared,2],[:chosen,0]],
                 Chain::UnseenConsumers.classify(row,["e"]).values
  end
end
