# frozen_string_literal: true

require "minitest/autorun"
require_relative "result_obligations"

class ResultObligationsTest < Minitest::Test
  def test_first_conversion_stops_value_flow_and_deduplicates_diamonds
    graph = Chain::Graph.new
    graph.add("receiver",:return,literal:"::String")
    graph.add("result",:return,source:"receiver",requires:[:free_result])
    %w[a b].each do |id|
      graph.add(id,:return,source:"result")
      graph.add("join",:return,source:id)
    end
    graph.add("join",:gate,source:"receiver")
    graph.add("join",:return,literal:"nil")
    graph.add("join",:return,source:"paid")
    tags,gaps = Chain::ResultObligations.trace(graph,"join",Set["paid"])
    assert_equal Set["nil"],tags
    assert_equal Set[[:conversion,"result",0],[:paid,"paid"]],gaps
  end
end
