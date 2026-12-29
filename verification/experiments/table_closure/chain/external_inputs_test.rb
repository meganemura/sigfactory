# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_inputs"

class ExternalInputsTest < Minitest::Test
  def test_identity_and_arity
    g = Chain::Graph.new
    table = {}.compare_by_identity
    %w[a b c d e].each_with_index do |id, i|
      g.add(id, :return, stop: :external_call)
      owner = ["::Shop", i == 3, "price"] unless i == 4
      table[g.rows.fetch(id).first] = [:gem, owner, i == 2 ? 1 : 0, "price"]
    end
    [false, true].each do |split|
      graph, missing, ids, extra = Chain::ExternalInputs.expand(g, [], g.rows.keys, table, split: split)
      assert_equal :external_call, graph.rows["e"].first.stop
      f = Chain::Choices.new
      f.add(0, graph, missing, ids, writers: false, literals: true, additional: extra)
      assert_equal 5, f.population
      assert_equal (split ? [0, 2, 3, 4] : [0, 3, 4]), f.curves.first
      Chain::Replay.verify([[graph, missing, ids]], f)
    end
  end

  def test_partial_contract_cannot_skip_other_producer
    g = Chain::Graph.new
    g.add("a", :return, stop: :external_call)
    g.add("a", :return, stop: :receiver)
    map = { g.rows["a"].first => [:gem, ["::Shop", false, "price"], 0, "price"] }
    graph, _, _, extra = Chain::ExternalInputs.expand(g, [], ["a"], map)
    assert_empty Chain::Supports.solve(graph, extra)["a"]
  end
end
