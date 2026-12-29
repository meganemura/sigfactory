# frozen_string_literal: true

require "minitest/autorun"
require_relative "path_price"

class PathPriceTest < Minitest::Test
  def test_prefix_sharing_requires_same_root_and_path
    a = ["x", "last", nil, nil, 1, %w[items last]]
    b = ["x", "first", nil, nil, 1, %w[items first]]
    c = ["y", "last", nil, nil, 1, %w[items last]]
    shared = Chain::PathPrice.keys("a", 0, a, true)
    assert_equal 1, (shared & Chain::PathPrice.keys("b", 0, b, true)).size
    assert_empty shared & Chain::PathPrice.keys("c", 0, c, true)
    assert_empty Chain::PathPrice.keys("a", 0, a, false) & Chain::PathPrice.keys("a", 1, a, false)
  end

  def test_joint_producer_and_each_hop
    g = Chain::Graph.new
    g.add("a", :pass, stop: :receiver)
    g.add("a", :pass, source: "y")
    d = { "a" => [["x", "last", nil, nil, 1, %w[items last]]] }
    keys = Chain::PathPrice.keys("a", 0, d["a"].first, true)
    all = keys + %w[x y]
    assert_includes Chain::PathPrice.replay(g, d, all, true), "a"
    all.each { |key| refute_includes Chain::PathPrice.replay(g, d, all - [key], true), "a" }
  end
end
