# frozen_string_literal: true

require "minitest/autorun"
require_relative "reverse_guards"

class ReverseGuardsTest < Minitest::Test
  def test_common_hypothesis_keeps_leak_and_stops_at_transform
    graph = Chain::Graph.new
    graph.add("x",:pass,stop: :outside)
    graph.add("y",:return,source:"x")
    graph.add("y",:return,literal:"::String")
    graph.add("z",:return,source:"x",requires:[:free_result])
    table = Chain::ReverseGuards.new([graph,%w[x y z],[],[],[]]).propose.solve
    assert_equal Set["::String"],table.values["x"]
    assert_equal({"x"=>Set["x","y"]},table.support)
    refute table.values.key?("z")
  end
end
