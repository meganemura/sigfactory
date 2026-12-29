# frozen_string_literal: true

require "minitest/autorun"
require_relative "minimum"

class MinimumTest < Minitest::Test
  def test_three_node_graphs
    keys = %i[a b c]
    choices = (0..3).flat_map { keys.combination(_1).to_a }
    512.times do |mask|
      graph = Chain::Graph.new
      keys.each { graph.add(_1, :write, literal: "nil") }
      keys.product(keys).each_with_index do |(x, y), i|
        graph.add(y, :pass, source: x) if mask[i] == 1
      end
      trial = Chain::Minimum.new(graph)
      exact = choices.find { trial.close(_1).size == 3 }.size
      bounds = trial.bounds
      assert_operator bounds[:lower], :<=, exact
      assert_operator bounds[:upper], :>=, exact
      assert_equal 3, trial.close(bounds[:decisions]).size
    end
  end

  def test_forced_cut_breaks_cycle
    graph = Chain::Graph.new
    graph.add("m:::Shop#initialize", :return, stop: :control_flow)
    graph.add(:field, :write, stop: :external)
    graph.add(:field, :write, source: :result)
    graph.add(:result, :read, source: :field)
    bounds = Chain::Minimum.new(graph).bounds
    assert_equal [:field], bounds[:decisions]
    assert_equal 1, bounds[:following]
    assert_equal 1, bounds[:lower]
  end
end
