# frozen_string_literal: true

require "minitest/autorun"
require_relative "formal_transfer"

class FormalTransferTest < Minitest::Test
  def test_only_annotated_occurrence_is_replaced
    graph = Chain::Graph.new
    graph.add("a", :return, stop: :local_binding)
    graph.add("b", :return, stop: :local_binding)
    graph.add("p", :pass, stop: :parameter_shape)
    links = {}.compare_by_identity
    links[graph.rows["a"].first] = [:formal, "p", [:lexical_binding]]
    trial = Chain::FormalTransfer.apply(graph, links, [:formal])
    assert_equal "p", trial.rows["a"].first.source
    assert_equal :local_binding, trial.rows["b"].first.stop
    assert_equal :local_binding, graph.rows["a"].first.stop
    assert_equal Set["p", "a"], Chain::Minimum.new(trial).close(["p"])
  end
end
