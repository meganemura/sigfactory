# frozen_string_literal: true

require "minitest/autorun"
require_relative "fallback_anchors"

class FallbackAnchorsTest < Minitest::Test
  def test_require_matching_right_branch_and_literal
    graph = Chain::Graph.new
    graph.add("a",:return,stop: :receiver,requires: [[:or_left,1]])
    graph.add("a",:return,literal: "::String",requires: [[:or_right,2]])
    classify = ->(tags) { Chain::FallbackAnchors.classify(graph.rows["a"],{1=>tags}) }
    assert_equal :missing, classify.call(Set["::String"])
    graph.add("a",:return,literal: "::String",requires: [[:or_right,1]])
    assert_equal :literal, classify.call(Set["::String"])
    assert_equal :unresolved, classify.call(nil)
    assert_equal :nil_only, classify.call(Set["nil"])
  end
end
