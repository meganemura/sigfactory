# frozen_string_literal: true

require "minitest/autorun"
require_relative "external_pairs"

class ExternalPairsTest < Minitest::Test
  def test_count_distinct_consumers_and_only_related_checks
    graph = Chain::Graph.new
    7.times { |i| graph.add(i,:input,source: "wide") }
    2.times { |i| graph.add(i,:input,source: "shared") }
    2.times { graph.add(1,:input,source: "single") }
    row = [graph,[],Set.new(%w[wide shared single other])]
    demands = { 1 => %w[wide shared single internal].map { |k| [k,nil,nil,nil,0,["price"]] } }
    run = [nil,nil,nil,nil,nil,demands]
    groups = Chain::ExternalPairs.groups(row,run)
    assert_equal({ "wide" => :wide, "shared" => :shared, "single" => :single, "other" => :no_path },groups)
    keys = Chain::GeneratorPaths.keys(run,groups,groups.values,first: false)
    assert_equal 3, keys.fetch(1).last.size
  end
end
