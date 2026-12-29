# frozen_string_literal: true

require "minitest/autorun"
require_relative "overlap_inputs"

class OverlapInputsTest < Minitest::Test
  def test_sibling_evidence
    g = Chain::Graph.new
    g.add("p:x",:input,stop: :unknown)
    sets = [Set["p:x","m:sell"]]
    assert_equal :no_edge, Chain::OverlapInputs.classify(g,sets)["p:x"]
    g.add("m:sell",:return,source: "p:x")
    assert_equal :sole_input, Chain::OverlapInputs.classify(g,sets)["p:x"]
    g.add("m:sell",:return,literal: "nil")
    assert_equal :one_input, Chain::OverlapInputs.classify(g,sets)["p:x"]
  end
end
