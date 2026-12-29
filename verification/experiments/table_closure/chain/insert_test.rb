# frozen_string_literal: true

require "minitest/autorun"
require_relative "insert"

class InsertTest < Minitest::Test
  def test_added_input_can_retract
    graph = Chain::Graph.new
    graph.add(:item, :pass, literal: "::Integer")
    graph.add(:sale, :return, source: :item)
    copy = Chain::Insert.attach(graph, [[:item, :price]])
    assert_equal 2, Chain::Insert.diff(graph, copy, {}, [:item])[:lost]
    assert_equal 2, graph.close.size
    assert_equal "::Integer", copy.close({ price: "::Integer" })[:sale].type
  end

  def test_joint_and_independent_inputs
    graph = Chain::Graph.new
    graph.add(:item, :pass, stop: :no_visible_call)
    graph.add(:sale, :return, source: :item)
    results = Chain::Insert.compare(graph, [[:item, :a], [:item, :b]], {})
    assert_equal 0, results[:sensitivity][:distinct][:direct]
    assert_equal 1, results[:sensitivity][:uniform][:direct]
    assert_equal 1, results[:sensitivity][:uniform][:followers]
    assert_equal 2, results[:sensitivity][:uniform][:support]
  end
end
