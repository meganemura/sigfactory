# frozen_string_literal: true

require "minitest/autorun"
require_relative "destination_packets"

class DestinationPacketsTest < Minitest::Test
  def trial(calls,late:Set.new)
    tree = Prism.parse("class Shop\n def buy(x); end\n def run; #{calls}; end\nend\nclass Outlet < Shop\n def buy(x); end\nend")
    assert tree.success?
    mods = %w[Shop Outlet].map.with_index do |owner,i|
      [owner,{"class"=>true,"objects"=>[owner,"Shop"].uniq,
        "methods"=>{"buy"=>["/runbox/app/shop.rb",2+4*i,"buy"]}}]
    end.to_h
    scan = Chain::DestinationPackets.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[7,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    id = "p:::Shop#buy(x)"
    graph.add(id,:outside,stop: :outside)
    scan.cohort = Set[id]
    model = scan.apply(Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]}))
    fees = model.prices.select { |_,v| v==:review }.keys
    fees.each { |fee| assert_nil model.replay(fees-[fee])[id] }
    [model.replay(fees)[id]&.types,fees.size]
  end

  def test_grounded_receiver
    scan = Chain::DestinationPackets.new({"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"]}}},Set.new)
    scan.setup(Prism.parse("class Shop; end").value,[],nil)
    scan.instance_variable_set(:@model,Struct.new(:seeds).new({}))
    scan.instance_variable_set(:@trace,[])
    types = Set["::Shop"]
    scan.instance_variable_set(:@ground,{"input"=>Struct.new(:types).new(types)})
    edges = []
    assert_equal ["Shop"],scan.from_product("input",edges)
    assert_equal :receiver_evidence,edges.first.kind
    types << [:decision,"unresolved"]
    assert_equal :unknown_source,catch(:blocked) { scan.from_product("input",[]) }
  end

  def test_matching_arm
    assert_equal [Set["::Integer"],2],trial("buy(1)")
    assert_nil trial("buy(1)",late:Set[["Outlet","buy"]]).first
    assert_nil trial("f { buy(1) }").first
    assert_nil trial("buy(1); buy(*unknown)").first
    assert_equal [Set["::Integer","::String"],3],trial("buy(1); buy('a')")
  end
end
