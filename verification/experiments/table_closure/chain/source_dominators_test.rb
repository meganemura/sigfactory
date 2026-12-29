# frozen_string_literal: true

require "minitest/autorun"
require_relative "source_dominators"

class SourceDominatorsTest < Minitest::Test
  def test_diamond_and_second_input
    graph = Chain::Graph.new
    %w[x y].each { |v| graph.add(v,:input,stop: :outside) }
    %w[a b].each do |v|
      graph.add(v,:pass,source:"x")
      graph.add("join",:pass,source:v)
    end
    %w[join y].each { |v| graph.add("both",:pass,source:v) }
    assert_equal [["x",3,3]],Chain::SourceDominators.analyze(Chain::Minimum.new(graph),Set["a","b","join","both"])
  end
end
