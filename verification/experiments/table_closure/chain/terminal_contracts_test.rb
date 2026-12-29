# frozen_string_literal: true

require "minitest/autorun"
require_relative "terminal_contracts"

class TerminalContractsTest < Minitest::Test
  def test_exclude_path_root_even_when_it_has_direct_consumers
    graph = Chain::Graph.new
    graph.add("slot",:input,source: "root")
    row = [graph,["slot"],Set["root","leaf"]]
    run = [nil,nil,nil,nil,nil,{ "slot" => [["root"]] }]
    groups = [{ "root" => :other_gem, "leaf" => :attributes }]
    assert_equal({ "leaf" => :generated },Chain::TerminalContracts.classify(row,run,groups.first))
  end
end
