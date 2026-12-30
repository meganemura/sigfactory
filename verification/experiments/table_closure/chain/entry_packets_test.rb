# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_packets"

class EntryPacketsTest < Minitest::Test
  def trial(calls,name:"buy",late:Set.new)
    parsed = Prism.parse("class Shop\n def #{name}(x,y); end\n def run(a); #{calls}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class"],"own"=>{},
      "methods"=>{name=>["/runbox/app/shop.rb",2,name]}}, "Class"=>{"methods"=>{"new"=>0}}}
    scan = Chain::EntryPackets.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    ids = %w[x y].map { |v| "p:::Shop##{name}(#{v})" }
    ids.each { |id| graph.add(id,:outside,stop: :outside) }
    inv = ids.to_h { |id| [id,[:untyped,nil]] }
    model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],inv))
    assert_equal 1,scan.packets.size
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_empty model.replay([])
    assert_equal 1,fees.size unless fees.empty?
    ids.map { |id| model.replay(fees)[id]&.types }
  end

  def test_shared
    assert_equal [Set["::Integer","::String"],Set["false"]],trial("buy(1,false); buy('a',false)")
    assert_equal [Set["::Integer"],nil],trial("buy(1,*a)")
    assert_equal [nil,nil],trial("buy(*a)")
    assert_equal [nil,nil],trial("buy(1,2)",late:Set[["Shop","buy"]])
  end

  def test_constructor
    assert_equal [Set["::Integer"],Set["nil"]],trial("::Shop.new(1,nil)",name:"initialize")
    assert_equal [nil,nil],trial("::Shop.new(1,nil)",name:"initialize",late:Set[["Shop","new"]])
  end
end
