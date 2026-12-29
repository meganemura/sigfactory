# frozen_string_literal: true

require "minitest/autorun"
require_relative "direct_kinds"

class DirectKindsTest < Minitest::Test
  def test_boundary_and_binding_are_distinct
    scan = Chain::DirectKinds.new({},0)
    assert_equal [:unseen_formal,:check],scan.row("input",[[:no_visible_call]]).take(2)
    assert_equal [:formal_binding,:derive],scan.row("input",[[:parameter_shape]]).take(2)
    assert_equal [:unknown,:mixed],scan.row("input",[[:no_visible_call],[:unknown_value]]).take(2)
  end

  def test_lexical_owner_required
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"sell"=>["/runbox/gems/ruby/gems/market-1.2/lib/shop.rb",1,"sell"]}}}
    scan = Chain::DirectKinds.new(table,0)
    edge = [:complex_call,:call_node,[1,2],"sell"]
    assert_equal [:unknown,:receiver],scan.row("x",[edge]).take(2)
    edge << ["::Shop",false,"sell"]
    assert_equal [:gem,:contract],scan.row("x",[edge]).take(2)
    table["Shop"]["methods"]["sell"][2] = "price"
    assert_equal [:unknown,:alias],scan.row("x",[edge]).take(2)
  end

  def test_direct_only
    graph = Chain::Graph.new
    graph.add("root",:pass,stop: :no_visible_call)
    graph.add("copy",:return,source:"root")
    graph.add("outside",:pass,stop: :unavailable)
    assert_equal ["root"],Chain::DirectCensus.rows([graph,graph.rows.keys,[],[],["outside"]]).keys
  end
end
