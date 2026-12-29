# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor_budget"

class ConstructorBudgetTest < Minitest::Test
  def test_other_stops_and_gates_remain
    graph = Chain::Graph.new
    %w[a b c].each { |id| graph.add(id,:return,stop: :external_constructor) }
    graph.add("b",:return,stop: :receiver)
    graph.add("c",:gate,source: "review")
    graph.add("review",:review,stop: :outside)
    model = Chain::Minimum.new(Chain::ConstructorBudget.relax(graph))
    assert_equal Set["a"], model.close([])
    assert_equal Set["a","c","review"], model.close(["review"])
    assert_empty Chain::Minimum.new(graph).close([])
  end
end
