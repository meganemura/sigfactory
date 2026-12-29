# frozen_string_literal: true

require "minitest/autorun"
require_relative "projection_bridges"

class ProjectionBridgesTest < Minitest::Test
  def test_transformation_is_not_a_bridge
    g = Chain::Graph.new
    g.add("a",:return,source:"hidden")
    g.add("hidden",:return,source:"b")
    g.add("c",:return,source:"hidden",requires:[:free_result])
    ids = Set["a","b","c"]
    assert_equal({peer: 2,no_hidden: 1},Chain::ProjectionBridges.measure(g,ids,ids,Set.new))
    assert_equal({anchor: 1},Chain::ProjectionBridges.measure(g,ids,["a"],Set["b"]))
  end
end
