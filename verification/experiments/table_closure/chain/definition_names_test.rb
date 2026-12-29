# frozen_string_literal: true

require "minitest/autorun"
require_relative "definition_names"

class DefinitionNamesTest < Minitest::Test
  def test_singleton_side_can_collide
    graph = Chain::Graph.new
    graph.add("slot",:gate,source:"review")
    row = [graph,["slot"],[],Set["review"]]
    run = Array.new(5) + [{"slot"=>[[["sell"]]]}]
    mod = {"methods"=>{"sell"=>["/runbox/gems/shop.rb"]},"own"=>{}}
    audit = -> { Chain::DefinitionNames.audit(row,run,{"Shop"=>mod}) }
    assert_equal({single_gem: 1},audit.call)
    mod["own"]["sell"] = nil
    assert_equal({multiple: 1},audit.call)
    mod["own"]["sell"] = mod["methods"]["sell"] = ["shop.rb",5,"sell"]
    assert_equal({same_location: 1},audit.call)
  end
end
