# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_copies"

class ProductCopiesTest < Minitest::Test
  INPUT = "p:::Shop#run(x)"
  FIELD = "v:::Shop@item"
  RESULT = "m:::Shop#make"
  OUTPUT = "m:::Shop#run"
  DEST = "p:::Shop#save(value)"

  def proof(body,more: "",target: RESULT,late: Set.new)
    tree = Prism.parse("class Shop\n def run(flag,x); #{body}; end\n def make; unknown; end\n def save(value); end\n #{more}\nend")
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "make"=>["/runbox/app/shop.rb",3,"make"],"save"=>["/runbox/app/shop.rb",4,"save"]}}}
    scan = Chain::ProductCopies.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[7,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    inv = {target=>[:untyped,nil],OUTPUT=>[:typed,"::String"],DEST=>[:typed,"::Symbol"]}
    inv.each_key { |id| g.add(id,:pass,stop: :local_binding) }
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    app = scan.apply_copies(m)
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    assert_empty m.replay([])
    app.replay(fees)[target]
  end

  def test_alias_survives_overwrite
    answer = proof("a = make; b = a; a = nil; b")
    assert_equal Set[OUTPUT],answer.products
    assert_includes answer.assumptions,:local_copy
    assert_equal 2,answer.decisions.size
    assert_equal Set[OUTPUT],proof("a = b = make; a").products
    assert_equal Set[OUTPUT],proof("a = x; x = nil; a",target: INPUT).products
  end

  def test_both_arms
    answer = proof("a = make; if flag; return a; else; save(a); end")
    assert_equal Set[OUTPUT,DEST],answer.products
    assert_equal 3,answer.decisions.size
    assert_equal Set[OUTPUT],proof("if flag; a = make; else; a = nil; end; a").products
    assert_equal Set["::String","nil"],proof("a = @item = unknown; a",target: FIELD).types
  end

  def test_unsafe_continuations
    ["a = make; a = nil; a","a = make; a = nil if flag; a",
     "a = make; return nil unless flag; a","a = make; check; a",
     "a = make; @item = a","a = make; [a].each { a = nil }; a",
     "a = make; eval('a = nil'); a","a = make; a.to_s"].each do |body|
      assert_nil proof(body),body
    end
    assert_nil proof("a = make; a",more: "def other; make; nil; end")
  end
end
