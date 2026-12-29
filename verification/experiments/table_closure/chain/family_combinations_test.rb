# frozen_string_literal: true

require "minitest/autorun"
require_relative "family_combinations"

class FamilyCombinationsTest < Minitest::Test
  def test_transitive_requirements_exclude_already_paid_inputs
    graph = Chain::Graph.new
    graph.add("fee",:review,stop: :outside)
    graph.add("input",:pass,stop: :no_visible_call)
    graph.add("result",:return,source: "input")
    graph.add("result",:gate,source: "fee")
    graph.add("result",:return,stop: :receiver)
    row = [graph,%w[input result],Set[],Set["fee"],Set[]]
    ways = Chain::FamilyCombinations.minimal(row,Set[])
    assert_equal [[:entry]], ways["input"]
    assert_equal [%i[entry send reviews]], ways["result"]
    assert_equal ({"result"=>[%i[send reviews]]}), Chain::FamilyCombinations.minimal(row,Set["input"])
  end
end
