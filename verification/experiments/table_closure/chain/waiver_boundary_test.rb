# frozen_string_literal: true

require "minitest/autorun"
require_relative "waiver_boundary"

class WaiverBoundaryTest < Minitest::Test
  def test_joint_checks_are_required_but_unpaid_contract_excludes_target
    graph = Chain::Graph.new
    %w[first second contract].each { |k| graph.add(k,:outside,stop: :outside) }
    graph.add("a",:gate,source: "first")
    graph.add("b",:return,source: "a")
    graph.add("b",:gate,source: "second")
    graph.add("c",:return,source: "contract")
    graph.add("c",:return,source: "b")
    row = [graph,%w[a b c],Set["contract"],Set["first","second"],Set[]]
    assert_equal ({"a"=>Set["first"],"b"=>Set["first","second"]}), Chain::WaiverBoundary.rows(row,Set[])
    assert_equal ({"b"=>Set["second"]}), Chain::WaiverBoundary.rows(row,Set["first"])
  end
end
