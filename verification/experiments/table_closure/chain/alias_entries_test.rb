# frozen_string_literal: true

require "minitest/autorun"
require_relative "alias_entries"

class AliasEntriesTest < Minitest::Test
  def trial(expr,late:Set.new,line:2,alias_line:2,macro:false)
    code = "class Shop\n def buy(x); end\n alias order buy\n def run; #{expr}; end\nend"
    code.sub!("alias order buy","alias_method :order, :buy") if macro
    tree = Prism.parse(code)
    assert tree.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "buy"=>[path,line,"buy"],"order"=>[path,alias_line,"buy"]}}}
    mods["Shop"]["itself"] = ["<Shop>","Module"]
    mods["Shop"]["own"] = {}
    mods["Module"] = {"methods"=>{"alias_method"=>0}}
    scan = Chain::AliasEntries.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    id = "p:::Shop#buy(x)"
    graph = Chain::Graph.new
    graph.add(id,:outside,stop: :no_visible_call)
    scan.cohort = Set[id]
    model = scan.apply(Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]}))
    assert_empty model.replay([])
    model.replay(model.prices.select { |_,v| v==:review }.keys)[id]&.types
  end

  def test_alias_identity
    assert_equal Set["::Integer"],trial("order(1)")
    assert_equal Set["::Integer"],trial("order(1)",macro:true)
    assert_equal Set["::Integer","::String"],trial("order(1); buy('a')")
    assert_nil trial("order(1)",line:9)
    assert_nil trial("order(1)",alias_line:9)
    assert_nil trial("order(1)",late:Set[["Shop","order"]])
    assert_nil trial("order(1); send(:order, false)")
    assert_nil trial("order(1); order(*unknown)")
  end
end
