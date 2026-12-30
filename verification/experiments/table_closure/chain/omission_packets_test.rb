# frozen_string_literal: true

require "minitest/autorun"
require_relative "omission_packets"

class OmissionPacketsTest < Minitest::Test
  def trial(calls,name:"buy",signature:"x,y=x",late:Set.new)
    parsed = Prism.parse("class Shop\n def #{name}(#{signature}); end\n def run(a); #{calls}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Kernel],"itself"=>["<Shop>","Class"],"own"=>{},
      "methods"=>{name=>["/runbox/app/shop.rb",2,name]}}, "Method"=>{"objects"=>["Method"],"methods"=>{"call"=>0}},"Kernel"=>{"methods"=>{"method"=>0}},"Class"=>{"methods"=>{"new"=>0}}}
    scan = Chain::OmissionPackets.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    ids = %w[x y].map { |v| "p:::Shop##{name}(#{v})" }
    ids.each { |id| graph.add(id,:outside,stop: :parameter_shape) }
    inv = ids.to_h { |id| [id,[:untyped,nil]] }
    model = scan.apply(Chain::ProductBaseline.new([graph,ids+["p:::Shop#run(a)"],[],[],[]],inv))
    @model = model
    assert_equal 1,scan.packets.size
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_empty model.replay([])
    assert_equal 1,fees.size unless fees.empty?
    ids.map { |id| model.replay(fees)[id]&.types }
  end

  def test_paid_boundary
    assert_equal [nil,nil],trial("buy(a)")
    fees = @model.prices.select { |_,v| v==:review }.keys
    assert_equal 2,@model.replay(fees+["boundary:p:::Shop#run(a)"]).size
  end

  def test_default
    assert_equal [Set["::Integer"],Set["::Integer","false"]],trial("buy(1); buy(2,false)")
    assert_equal [Set["::Integer"],Set["false"]],trial("buy(1,false)")
    assert_equal [nil,nil],trial("nil")
    assert_nil trial("buy(1)",signature:"x,z=(x=false),y=x").last
  end

  def test_suffix
    assert_equal [nil,Set["false"]],trial("buy(*a,false)",signature:"x,*rest,y")
    assert_nil trial("buy(1,*a)",signature:"x,*rest,y").last
  end

  def test_method
    assert_equal [Set["::Integer"],Set["::Integer"]],trial("method(:buy).call(1)")
    assert_equal [nil,nil],trial("method(:buy).call(1)",late:Set[["Method","call"]])
    assert_equal [nil,nil],trial("method(:buy)")
  end
end
