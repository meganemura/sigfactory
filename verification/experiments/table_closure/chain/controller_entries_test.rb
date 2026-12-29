# frozen_string_literal: true

require "minitest/autorun"
require_relative "controller_entries"

class ControllerEntriesTest < Minitest::Test
  def setup
    @late = Set.new
    mods = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"size"=>["shop.rb",1,"size"]}}}
    @scan = Chain::ControllerEntries.new({"modules"=>mods,"constants"=>[]},@late)
    @scan.attach_external(Chain::Graph.new,[],nil)
    @scan.instance_variable_set(:@needs,Set.new)
    @owner = "ActionController::ShopAccess"
    @root = "external:" + JSON.generate([["::#{@owner}",false,"shop"],nil])
    @scan.instance_variable_set(:@entries,{@root=>["::Shop",["controller assumption"]]})
  end

  def test_container_only
    calls = Prism.parse("shop; shop(1); shop { 1 }; shop[:input]").value.statements.body
    results = calls.map { |call| @scan.shared_result(@owner,false,call) }
    assert_equal [Set["::Shop"],nil,nil,nil],results
    assert_nil @scan.shared_result("Other",false,calls.first)
  end

  def test_first_lookup
    graph = Chain::Graph.new
    fee = 'review:["target",0,0]'
    graph.add("target",:gate,source: fee)
    demands = {"target"=>[[@root,["size"]]]}
    assert_equal({located: 1},@scan.first_steps(graph,[fee],demands))
    @late << ["Shop","size"]
    assert_equal({unresolved: 1},@scan.first_steps(graph,[fee],demands))
    assert_equal fee,graph.rows["target"].first.source
  end
end
