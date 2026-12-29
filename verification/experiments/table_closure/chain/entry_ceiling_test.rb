# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_ceiling"

class EntryCeilingTest < Minitest::Test
  def test_partial_inputs_preserve_review_and_other_stops
    graph = Chain::Graph.new
    %w[a b c d].each { |id| graph.add(id,:pass,stop: :no_visible_call) }
    graph.add("b",:pass,stop: :receiver)
    graph.add("c",:gate,source: "review")
    graph.add("review",:review,stop: :outside)
    graph.add("result",:return,source: "a")
    model = Chain::EntryCeiling.relax(graph,Set["a","b","c"])
    assert_equal Set["a","result"], model.close([])
    assert_equal Set["a","result","review","c"], model.close(["review"])
    assert_empty Chain::Minimum.new(graph).close([])
  end
end
