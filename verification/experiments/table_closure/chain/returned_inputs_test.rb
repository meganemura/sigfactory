# frozen_string_literal: true

require "minitest/autorun"
require_relative "returned_inputs"

class ReturnedInputsTest < Minitest::Test
  def trial(expr,args:"x",cycle:false,late:false)
    tree = Prism.parse("class Shop\n def run(#{args}); #{expr}; end\nend")
    assert tree.success?
    methods = {"run"=>["/runbox/app/shop.rb",2,"run"]}
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::ReturnedInputs.new({"constants"=>modules.keys,"modules"=>modules},
      late ? Set[["Shop","run"]] : Set.new)
    scan.prepare(tree.value,[[3,"/shop.rb",0]])
    id,src = "p:::Shop#run(x)","m:::Shop#run"
    g = Chain::Graph.new
    g.add(id,:outside,stop: :no_visible_call)
    g.add(src,:return,source:id)
    inv = {id=>[:untyped,nil],src=>cycle ? [:untyped,nil] : [:typed,"::String"]}
    model = scan.apply(Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv))
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_nil model.replay([])[id]
    assert_nil model.replay(fees)[id] if cycle
    model.replay(cycle ? fees+[src] : fees)[id]
  end

  def test_totality
    proof = trial("y = x; return y if x; x")
    assert_equal Set["::String"],proof.types
    assert_equal Set["m:::Shop#run"],proof.products
    assert_equal Set[[:decision,"m:::Shop#run"]],trial("x",cycle:true).types
    assert trial("x",args:"x: nil")
    assert trial("x && x")
    assert_nil trial("x || nil")
    assert_nil trial("x = nil; x")
    assert_nil trial("raise unless x; x")
    assert_nil trial("x",args:"x, y = risky")
    assert_nil trial("x",args:"*x")
    assert_nil trial("x",late:true)
    assert_nil trial("return nil if x; x")
    assert_nil trial("yield; x")
    assert_nil trial("begin; x; ensure; return nil; end")
    assert_nil trial("x",args:"x, y = (x = nil)")
    assert trial("if x; y = x; else; y = x; end; y")
    assert_nil trial("if x; y = x; end; y")
  end
end
