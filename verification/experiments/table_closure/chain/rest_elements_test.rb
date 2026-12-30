# frozen_string_literal: true

require "minitest/autorun"
require_relative "rest_elements"

class RestElementsTest < Minitest::Test
  def trial(calls,boundary:false,params:"*x, **y",name:"buy",late:Set.new)
    parsed = Prism.parse("class Shop\n def #{name}(#{params}); end\n def run(a); #{calls}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class"],"own"=>{},
      "methods"=>{name=>["/runbox/app/shop.rb",2,name]}}, "Class"=>{"methods"=>{"new"=>0}}}
    scan = Chain::RestElements.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    ids = %w[x y].map { |v| "p:::Shop##{name}(#{v})" }
    ids.each { |id| graph.add(id,:outside,stop: :parameter_shape) }
    inv = ids.to_h { |id| [id,[:untyped,nil]] }
    if boundary
      origin = "p:::Shop#run(a)"
      graph.add(origin,:outside,stop: :outside)
      inv[origin] = [:interface,nil]
    end
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_empty model.replay([])
    assert_equal 1,fees.size unless fees.empty?
    if boundary
      assert_empty model.replay(fees)
      fees << "boundary:"+origin
    end
    ids.map { |id| model.replay(fees)[id]&.types }
  end

  def test_rest
    assert_equal [Set[[:decision,"boundary:p:::Shop#run(a)"]],nil],trial("buy(a)",boundary:true)
    assert_equal [Set["::Integer","::String"],Set["false"]],trial("buy(1,'x', a:false)")
    assert_equal [Set["::Integer"],Set["::String"]],trial("buy(0,1,false,a:2,b:'x')",params:"a0,*x,z,a:,**y")
    assert_equal [nil,nil],trial("buy()")
    assert_equal [nil,nil],trial("buy(1,*a)")
    assert_equal [nil,nil],trial("buy(1,a:2); buy(*a)")
    assert_equal [Set["::Integer"],Set["true"]],trial("buy(*[1], **{a:true})")
    assert_equal [nil,nil],trial("buy(1,a:2)",late:Set[["Shop","buy"]])
  end
end
