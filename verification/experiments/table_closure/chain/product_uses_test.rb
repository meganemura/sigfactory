# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_uses"

class ProductUsesTest < Minitest::Test
  FIELD = "v:::Shop@item"
  RESULT = "m:::Shop#make"
  OUTPUT = "m:::Shop#run"
  DEST = "p:::Shop#save(value)"

  def proof(body,more: "",target: RESULT,late: Set.new)
    tree = Prism.parse("class Shop\n def run; #{body}; end\n def make; unknown; end\n def save(value); end\n #{more}\nend")
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "make"=>["/runbox/app/shop.rb",3,"make"],"save"=>["/runbox/app/shop.rb",4,"save"]}}}
    scan = Chain::ProductUses.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[7,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    inv = {target=>[:untyped,nil],OUTPUT=>[:typed,"::String"],DEST=>[:typed,"::Symbol"]}
    inv.each_key { |id| g.add(id,:pass,stop: :outside) }
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    app = scan.apply_uses(m)
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    assert_empty m.replay([])
    app.replay(fees)[target]
  end

  def test_actual_and_tail
    answer = proof("if active; make; else; save(make); end")
    assert_equal Set[OUTPUT,DEST],answer.products
    assert_equal 4,answer.decisions.size
    assert_equal Set["::String"],proof("return make").types
  end

  def test_all_calls
    assert_nil proof("make",more: "def other; make; nil; end")
    assert_nil proof("make",more: "def other; send(:make); end")
    assert_nil proof("make",late: Set[["Shop","make"]])
    assert_nil proof("make.to_s")
    assert_nil proof("begin; make; ensure; raise; end")
    assert_nil proof("@item = make")
  end

  def test_stores
    answer = proof("@item = unknown",target: FIELD)
    assert_equal Set["nil","::String"],answer.types
    assert_equal 1,answer.decisions.size
    assert_includes answer.assumptions,:all_stores
    assert_nil proof("@item = unknown",target: FIELD,more: "attr_writer :item")
    assert_nil proof("@item = unknown",target: FIELD,more: "def other; @item = 0; nil; end")
    assert_nil proof("@item = unknown",target: FIELD,more: "def other; instance_variable_set(name,0); end")
    assert_nil proof("@item ||= x",target: FIELD)
    assert_nil proof("save(@item = unknown)",target: FIELD)
  end
end
