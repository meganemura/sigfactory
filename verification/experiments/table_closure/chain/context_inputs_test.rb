# frozen_string_literal: true

require "minitest/autorun"
require_relative "context_inputs"

class ContextInputsTest < Minitest::Test
  ID = "p:::Shop#buy(item)"
  INPUT = "p:::Shop#run(target)"
  RESULT = "m:::Shop#amount"

  def trial(calls,receiver:"::Shop | ::Other",late:Set.new,extra:[])
    parsed = Prism.parse("class Shop\n def buy(item); end\n def run(target); #{calls}; end\n def amount; 1; end\nend")
    assert parsed.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop","Kernel"],"methods"=>{"buy"=>[path,2,"buy"],"amount"=>[path,4,"amount"]}},
      "Kernel"=>{"methods"=>{"send"=>0}},"Array"=>{"class"=>true,"objects"=>["Array"],"methods"=>{"each"=>0}},"Other"=>{"class"=>true,"objects"=>["Other"],"methods"=>{"buy"=>[path,99,"buy"]}}}
    scan = Chain::ContextInputs.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    inv = {ID=>[:untyped,nil],INPUT=>[:typed,receiver],RESULT=>[:typed,"::Integer"]}
    inv.each_key { |id| graph.add(id,:outside,stop: :outside) }
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv),extra)
    fees = model.prices.select { |_,v| v==:review }.keys
    fees.each { |f| refute model.replay(fees-[f]).key?(ID) }
    model.replay(fees)[ID]
  end

  def test_block
    proof = trial("buy(1); each { buy(false) }")
    assert_equal Set["::Integer","false"],proof.types
    assert_nil trial("each { buy(false) }")
    assert_nil trial("buy(1); each { buy(amount) }")
  end

  def test_view
    site = ->(src) { Chain::ProductCallers::Site.new(Prism.parse(src).value.statements.body.first,true,nil) }
    proof = trial("buy(1)",extra:[site.call("buy('x')")])
    assert_equal Set["::String","::Integer"],proof.types
    assert_nil trial("buy(1)",extra:[site.call("buy(unknown)")])
  end

  def test_reflection
    proof = trial("send(:buy, false)")
    assert_equal Set["false"],proof.types
    assert_equal 2,proof.decisions.size
    assert_nil trial("send(:buy, false)",late:Set[["Kernel","send"]])
    assert_nil trial("buy(1); method(:buy)")
  end

  def test_nested_yields
    proof = trial("[1].each { [2].each { buy(false) } }")
    assert_equal Set["false"],proof.types
    assert_equal 3,proof.decisions.size
    assert_nil trial("each { [2].each { buy(false) } }")
    assert_nil trial("[1].each { buy(false) }",late:Set[["Array","each"]])
  end
end
