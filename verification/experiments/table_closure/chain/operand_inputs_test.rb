# frozen_string_literal: true

require "minitest/autorun"
require_relative "operand_inputs"

class OperandInputsTest < Minitest::Test
  ID = "p:::Shop#buy(item)"
  INPUT = "p:::Shop#run(target)"
  RESULT = "m:::Shop#amount"

  def trial(calls,receiver:"::Shop | ::Other",late:Set.new,extra:[],formal:"item")
    parsed = Prism.parse("class Shop\n def buy(#{formal}); end\n def run(target); #{calls}; end\n def amount; 1; end\nend")
    assert parsed.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop","Kernel"],"methods"=>{"buy"=>[path,2,"buy"],"amount"=>[path,4,"amount"]}},
      "Kernel"=>{"methods"=>{"send"=>0}},"Array"=>{"class"=>true,"objects"=>["Array"],"methods"=>{"each"=>0}},"Other"=>{"class"=>true,"objects"=>["Other"],"methods"=>{"buy"=>[path,99,"buy"]}}}
    scan = Chain::OperandInputs.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    inv = {ID=>[:untyped,nil],INPUT=>[:typed,receiver],RESULT=>[:typed,"::Integer"]}
    inv.each_key { |id| graph.add(id,:outside,stop: :outside) }
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv),extra)
    fees = model.prices.select { |_,v| v==:review }.keys
    fees.each { |f| refute model.replay(fees-[f]).key?(ID) }
    model.replay(fees)[ID]
  end

  def test_join
    assert_equal Set["::Shop","nil"],trial("buy(if target then self end)").types
    assert_equal Set["::Integer","::String"],trial("v=1; v='s' if target; buy(v)").types
    assert_nil trial("v=1; v=outside if target; buy(v)")
    assert_nil trial("v=1; each { v=false }; buy(v)")
    assert_nil trial("buy(1); each { buy(self) }")
  end

  def test_default
    assert_equal Set["::String","::Integer"],trial("buy; buy(1)",formal:"item='x'").types
    assert_nil trial("buy",formal:"item=missing")
    assert_equal Set["::Integer"],trial("buy(1)",formal:"item=missing").types
  end

  def test_view
    site = ->(src) { Chain::ProductCallers::Site.new(Prism.parse(src).value.statements.body.first,true,nil) }
    assert_equal Set["false","::Integer","nil"],trial("buy(1)",extra:[site.call("buy(flag ? false : nil)")]).types
    assert_nil trial("buy(1)",extra:[site.call("buy(flag ? false : unknown)")])
  end

  def test_keyword_origin_and_shadow
    proof = trial("buy",formal:"item: amount")
    assert_equal Set[RESULT],proof.products
    assert_equal 2,proof.decisions.size
    assert_nil trial("buy",formal:"item: amount",late:Set[["Shop","amount"]])
    actual = trial("item=1; buy(item:)",formal:"item: missing")
    assert_equal Set["::Integer"],actual.types
    assert_nil trial("item=1; each { |item| buy(item:) }; buy(item:)",formal:"item:")
  end
end
