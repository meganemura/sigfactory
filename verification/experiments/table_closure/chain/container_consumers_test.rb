# frozen_string_literal: true

require "minitest/autorun"
require_relative "container_consumers"

class ContainerConsumersTest < Minitest::Test
  INPUT = "p:::Shop#run(x)"
  RECV = "p:::Shop#run(peer)"
  OUTPUT = "m:::Shop#run"
  FIELD = "v:::Shop@data"
  DEST = "p:::Shop#save(value)"

  def trial(body,late: Set.new,receiver: "::Shop",output: "::String",line: 3)
    tree = Prism.parse("class Shop\n def run(x, peer); #{body}; end\n def save(value); end\nend")
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "save"=>["/runbox/app/shop.rb",line,"save"]}}}
    scan = Chain::ContainerConsumers.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    g.add(INPUT,:pass,stop: :outside)
    inv = {INPUT=>[:untyped,nil],OUTPUT=>[:typed,output],FIELD=>[:typed,"::Hash[::Symbol, ::Integer]"],
      DEST=>[:typed,"::Array[::Symbol]"],RECV=>[:typed,receiver]}
    (inv.keys - [INPUT]).each { |id| g.add(id,:pass,stop: :outside) }
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    app = scan.apply_consumers(m)
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    assert_empty m.replay([])
    app.replay(fees)[INPUT]
  end

  def test_containers
    p = trial("y = [x]; x=nil; y",output:"::Array[::String]")
    assert_equal Set[OUTPUT],p.products
    assert_equal Set["::String"],p.types
    assert_equal Set["::Integer"],trial("@data={a:x}; nil").types
    assert_equal Set["::String"],trial("[1,{a:x}]",output:"[::Integer, {a: ::String}]").types
    assert_equal Set["::Symbol"],trial("peer.save([x])").types
    assert_equal Set["::Integer","::String"],trial("if peer; return [x]; else; @data={a:x}; end",output:"::Array[::String]").types
  end

  def test_rejections
    assert_nil trial("[x] if peer",output:"::Array[::Integer]")
    assert_nil trial("{a:x,a:nil}",output:"::Hash[::Symbol, ::Integer]")
    assert_nil trial("y=[x]; y.clear; y",output:"::Array[::Integer]")
    assert_nil trial("[*x]",output:"::Array[::Integer]")
    assert_nil trial("[x]",output:"::Array[untyped]")
    assert_nil trial("[x]",output:"::Array[::Integer] | ::String")
    assert_nil trial("peer.save([x])",late:Set[["Shop","save"]])
  end
end
