# frozen_string_literal: true

require "minitest/autorun"
require_relative "destination_obligations"

class DestinationObligationsTest < Minitest::Test
  def trial(expr,typed:true,hypothesis:false,late:Set.new,override:false)
    tree = Prism.parse("class Shop\n def price; 1; end\n def current; self; end; def run(x); #{expr}; end\nend")
    assert tree.success?
    methods = {"price"=>["/runbox/app/shop.rb",2,"price"],"current"=>["/runbox/app/shop.rb",3,"current"],"run"=>["/runbox/app/shop.rb",3,"run"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    mods["Sale"] = {"class"=>true,"objects"=>%w[Sale Shop],"methods"=>{"price"=>0}} if override
    scan = Chain::DestinationObligations.new({"constants"=>mods.keys,"modules"=>mods},late)
    scan.prepare(tree.value,[[4,"/shop.rb",0]])
    id,src,out = "m:::Shop#run","p:::Shop#run(x)","m:::Shop#price"
    graph = Chain::Graph.new
    [id,src,out,"m:::Shop#current"].each { |k| graph.add(k,:outside,stop: :receiver) }
    inv = {"m:::Shop#current"=>[:typed,"::Shop"],id=>[:untyped,nil],src=>typed ? [:typed,"::Shop"] : [:untyped,nil],out=>[:typed,"::Integer"]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    copy = scan.apply(model,[id],hypothesis:hypothesis)
    fees = copy.prices.select { |_,v| v==:review }.keys
    assert_empty model.replay(fees & model.prices.keys)
    fees.each { |fee| assert_nil copy.replay(fees-[fee])[id] }
    [copy.replay(fees)[id],fees.size]
  end

  def test_destinations
    proof,n = trial("flag ? x.price : x.price")
    assert_equal 2,n
    nested,charges = trial("current.price")
    assert_equal 2,charges
    assert_includes nested.products,"m:::Shop#current"
    assert_equal Set["::Integer"],proof.types
    assert_equal Set["p:::Shop#run(x)","m:::Shop#price"],proof.products
    assert_nil trial("x.price",typed:false).first
    assert_includes trial("x.price",typed:false,hypothesis:true).first.assumptions,:hypothetical_destination
    assert_nil trial("x.price",override:true).first
    assert_nil trial("x.price(1)").first
    assert_nil trial("x.price",late:Set[["Shop","price"]]).first
    assert_nil trial("x.price { break 2 }").first
  end
end
