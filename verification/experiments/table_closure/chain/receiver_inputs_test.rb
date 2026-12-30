# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_inputs"

class ReceiverInputsTest < Minitest::Test
  ID = "p:::Shop#buy(item)"
  RESULT = "m:::Customer#store"

  def trial(calls,type:"::Shop",late:Set.new)
    parsed = Prism.parse("class Shop\n def buy(item); end\nend\nclass Customer\n def run; #{calls}; end\n def store; Shop.new; end\n def buy(x); end\nend")
    assert parsed.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["Class"],"methods"=>{"buy"=>[path,2,"buy"]}},
      "Class"=>{"class"=>true,"methods"=>{"new"=>0}},
      "Customer"=>{"class"=>true,"objects"=>["Customer"],"methods"=>{"store"=>[path,6,"store"],"buy"=>[path,7,"buy"]}}}
    scan = Chain::ReceiverInputs.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[8,"/shop.rb",0]],Chain::FixedContracts.allocate)
    graph = Chain::Graph.new
    inv = {ID=>[:untyped,nil],RESULT=>[:typed,type]}
    inv.each_key { |id| graph.add(id,:outside,stop: :outside) }
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
    fees = model.prices.select { |_,v| v==:review }.keys
    fees.each { |f| refute model.replay(fees-[f]).key?(ID) }
    model.replay(fees)[ID]
  end

  def test_return_and_assignment
    proof = trial("buy('other'); t = store; t.buy(1)")
    assert_equal Set["::Integer"],proof.types
    assert_equal Set[RESULT],proof.products
    assert_equal 2,proof.decisions.size
    assert_equal Set["::Integer"],trial("Shop.new.buy(1)").types
    assert_equal Set["::Integer","false"],trial("Shop.new.buy(1); store.buy(false)",type:"::Shop | ::Customer").types
  end

  def test_unknown
    assert_nil trial("store.buy(1)",type:"::Shop | ::Other")
    assert_nil trial("store.buy(1)",type:"untyped")
    assert_nil trial("store.buy(1)",late:Set[["Customer","store"]])
    assert_nil trial("Shop.new.buy(1)",late:Set[["Class","new"]])
    assert_nil trial("t = store; t = unknown if flag; t.buy(1)")
    assert_nil trial("store.buy(1); external.buy(false)")
  end
end
