# frozen_string_literal: true

require "minitest/autorun"
require_relative "super_entries"

class SuperEntriesTest < Minitest::Test
  def trial(expr,params:"a",late:Set.new,middle:false,extended:false)
    code = "class Shop\n def buy(x); end\nend\nclass Sale < Shop\n def buy(#{params}); #{expr}; end\nend"
    tree = Prism.parse(code)
    assert tree.success?
    path = "/runbox/app/shop.rb"
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>[path,2,"buy"]}},
      "Sale"=>{"class"=>true,"objects"=>%w[Sale Shop],"methods"=>{"buy"=>[path,5,"buy"]}}}
    if extended
      mods["Sale"]["class"] = false
      mods["Shop"]["itself"] = ["<Shop>","Sale","Shop"]
    end
    if middle
      mods["Sale"]["objects"].insert(1,"Tax")
      mods["Tax"] = {"class"=>false,"methods"=>{"buy"=>0}}
    end
    scan = Chain::SuperEntries.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[6,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    id,src = "p:::Shop#buy(x)","p:::Sale#buy(a)"
    [id,src].each { |key| graph.add(key,:outside,stop: :no_visible_call) }
    scan.cohort = Set[id]
    inv = {id=>[:untyped,nil],src=>[:typed,"::String"]}
    model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
    assert_empty model.replay([])
    model.replay(model.prices.select { |_,v| v==:review }.keys)[id]&.types
  end

  def test_next_definition
    assert_equal Set["::String"],trial("super")
    assert_equal Set["::String"],trial("super",extended:true)
    assert_equal Set["::Integer"],trial("super(1)")
    assert_equal Set["::Integer","::String"],trial("a ? super(1) : super")
    assert_nil trial("super",middle:true)
    assert_nil trial("super",late:Set[["Shop","buy"]])
    assert_nil trial("a=1; super")
    assert_nil trial("super",params:"a=1")
    assert_nil trial("super(*a)")
  end
end
