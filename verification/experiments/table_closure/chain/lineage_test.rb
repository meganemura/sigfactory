# frozen_string_literal: true

require "minitest/autorun"
require_relative "lineage"

class LineageTest < Minitest::Test
  def test_two_ancestors_and_unrelated_class
    graph = Chain::Graph.new
    modules = {}
    %w[Base Prices Other].each { graph.add("v:::#{_1}@price", :write, stop: :outside) }
    %w[Shop Market].each do |name|
      modules[name] = { "objects" => [name, "Base", "Prices"] }
      graph.add("v:::#{name}@price", :write, stop: :no_visible_write)
      graph.add("p:::#{name}#sell(x)", :pass, source: "v:::#{name}@price")
    end
    result = Chain::Lineage.profile(graph, modules, [])[:trace].first
    assert_equal 2, result[:inputs]
    assert_equal 2, result[:carriers]
    assert_equal [2, 2], result[:lost]
    refute result[:optional]
    assert_raises(RuntimeError) do
      Chain::Lineage.attach_writers(graph, { ["v:::Prices@price"] => ["v:::Shop@price", "v:::Base@price"] })
    end
    assert_equal :no_visible_write, graph.rows.fetch("v:::Shop@price").first.stop
  end
end
