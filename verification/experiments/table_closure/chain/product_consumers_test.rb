# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_consumers"

class ProductConsumersTest < Minitest::Test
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
    scan = Chain::ProductConsumers.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    g.add(INPUT,:pass,stop: :outside)
    inv = {INPUT=>[:untyped,nil],OUTPUT=>[:typed,output],FIELD=>[:typed,"::Integer"],
      DEST=>[:typed,"::Symbol"],RECV=>[:typed,receiver]}
    (inv.keys - [INPUT]).each { |id| g.add(id,:pass,stop: :outside) }
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    app = scan.apply_consumers(m)
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    assert_empty m.replay([])
    app.replay(fees)[INPUT]
  end

  def test_identity
    assert_equal Set[OUTPUT],trial("copy = x; x = nil; copy").products
    assert_equal Set[FIELD],trial("@data = x; nil").products
    assert_equal Set[OUTPUT,FIELD],trial("if peer; return x; else; @data = x; end").products
    assert_equal Set[OUTPUT],trial("return x unless peer; x").products
  end

  def test_call
    proof = trial("peer.save(x)")
    assert_equal Set[RECV,DEST],proof.products
    assert_equal Set["::Symbol"],proof.types
    assert_equal 2,proof.decisions.size
    assert_includes proof.assumptions,:fixed_definitions
    assert_equal Set[DEST],trial("save(x)").products
  end

  def test_not_total
    ["x = nil; x","raise; x","save(x) if peer","peer = x; peer.save(x)",
      "peer&.save(x)","save(x.to_s)","if peer; x; end","save(x) { break }"].each do |body|
      assert_nil trial(body),body
    end
    assert_nil trial("peer.save(x)",receiver: "::Object")
    assert_nil trial("save(x)",late: Set[["Shop","save"]])
    assert_nil trial("save(x)",line: 4)
    assert_nil trial("x",output: "untyped")
  end
end
