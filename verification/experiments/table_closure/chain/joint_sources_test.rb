# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_sources"

class JointSourcesTest < Minitest::Test
  def test_paid_cut_and_multiple_inputs
    g = Chain::Graph.new
    g.add("a",:pass,source:"b")
    g.add("a",:pass,source:"c")
    g.add("b",:pass,source:"d")
    %w[c d].each { |key| g.add(key,:contract,stop: :outside) }
    model = Chain::Minimum.new(g)
    assert_equal Set["c","d"],Chain::JointSources.boundary(model,"a",Set.new)
    assert_equal Set["c"],Chain::JointSources.boundary(model,"a",Set["b"])
  end
end
