# frozen_string_literal: true

require "minitest/autorun"
require_relative "assignment_sources"

class AssignmentSourcesTest < Minitest::Test
  def plans(body,other = "")
    scan = Chain::AssignmentSources.new
    scan.scan(Prism.parse("class Shop; def sell; #{body}; end; #{other}; end").value)
    key = scan.defs.keys.first
    graph = Chain::Graph.new
    graph.add(scan.method_id(key),:return,stop: :outside)
    graph.add(scan.field(key,:@item),:write,stop: :outside)
    scan.plans(graph,graph.rows.keys.to_set)
  end

  def test_unique_tail_write
    assert_equal 1, plans("@item = price").size
    assert_empty plans("return nil if closed?; @item = price")
    assert_empty plans("@item = price; nil")
    assert_empty plans("@item = price","def reset; @item = nil; end")
    assert_empty plans("@item = price","def reset; @item ||= nil; end")
  end
end
