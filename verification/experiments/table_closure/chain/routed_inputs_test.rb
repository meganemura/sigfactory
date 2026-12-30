# frozen_string_literal: true

require "minitest/autorun"
require_relative "routed_inputs"

class RoutedInputsTest < Minitest::Test
  ID = "p:::Shop#buy(item)"
  INPUT = "p:::Shop#run(target)"
  RESULT = "m:::Shop#amount"

  def trial(calls,receiver:"::Shop | ::Other",late:Set.new)
    parsed = Prism.parse("class Shop\n def buy(item); end\n def run(target); #{calls}; end\n def amount; 1; end\nend")
    assert parsed.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>[path,2,"buy"],"amount"=>[path,4,"amount"]}},
      "Other"=>{"class"=>true,"objects"=>["Other"],"methods"=>{"buy"=>[path,99,"buy"]}}}
    scan = Chain::RoutedInputs.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    inv = {ID=>[:untyped,nil],INPUT=>[:typed,receiver],RESULT=>[:typed,"::Integer"]}
    inv.each_key { |id| graph.add(id,:outside,stop: :outside) }
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
    fees = model.prices.select { |_,v| v==:review }.keys
    fees.each { |f| refute model.replay(fees-[f]).key?(ID) }
    model.replay(fees)[ID]
  end

  def test_union
    result = trial("buy(1); target.buy('abc')")
    assert_equal Set["::Integer","::String"],result.types
    assert_equal Set[INPUT],result.products
    assert_equal 1,result.decisions.size
    assert_equal Set["::Integer"],trial("buy(1); target.buy('abc')",receiver:"::Other").types
    assert_nil trial("target.buy('abc')")
    assert_nil trial("buy(1); target.buy('abc')",receiver:"::Shop | ::Unknown")
  end

  def test_nested_source
    proof = trial("buy(amount); buy(false)")
    assert_equal Set["::Integer","false"],proof.types
    assert_equal Set[RESULT],proof.products
    assert_equal 2,proof.decisions.size
    assert_nil trial("buy(amount)",late:Set[["Shop","amount"]])
  end

  def test_veto
    assert_nil trial("buy(1); buy(external)")
    assert_nil trial("buy(1); send(:buy, false)")
    assert_nil trial("buy(1); target.buy(*values)")
    assert_nil trial("buy(1); each { buy(false) }")
    assert_nil trial("buy(1)",late:Set[["Shop","buy"]])
  end
end
