# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_sends"

class SingletonSendsTest < Minitest::Test
  def test_match_terminal_name_and_fail_closed_on_incomplete_requests
    graph = Chain::Graph.new
    graph.add("slot",:return,source:"input",requires:[:free_result])
    graph.add("slot",:gate,source:"review")
    reader = Chain::SingletonSends.new
    edges = graph.rows.fetch("slot")
    requests = [["input",%w[items size]]]
    assert_equal ["size"],reader.selectors(edges,requests)
    assert_nil reader.selectors(edges,[])
    assert_nil reader.selectors(edges,requests*2)
  end
end
