# frozen_string_literal: true

require "minitest/autorun"
require_relative "upstream"

class UpstreamTest < Minitest::Test
  def test_all_complete_plans_without_target_seeds
    g = Chain::Graph.new
    %w[x y z].each { |id| g.add(id, :input, stop: :outside) }
    %w[x y].each { |id| g.add("mid", :pass, source: id) }
    g.add("a", :pass, source: "mid")
    %w[a z].each { |id| g.add("b", :pass, source: id) }
    targets = Set["a", "b"]
    paths = Chain::Upstream.proofs(g, targets, Set.new)
    assert_equal [Set["mid"], Set["x", "y"]], paths.fetch("a")
    assert_equal [Set["mid", "z"], Set["x", "y", "z"]], Chain::Upstream.covers(paths)
    keys = %w[x y z mid]
    (0..keys.size).each do |n|
      keys.combination(n) do |inputs|
        actual = Chain::PathPrice.replay(g, {}, inputs, false) & targets
        predicted = paths.select { |_, ways| ways.any? { _1.subset?(inputs.to_set) } }.keys.to_set
        assert_equal actual, predicted
      end
    end
    assert_empty Chain::Upstream.covers(Chain::Upstream.proofs(g, targets, Set["z"]))
  end
end
