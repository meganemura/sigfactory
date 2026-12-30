# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "returned_stores"

class ReturnedStoresTest < Minitest::Test
  def trial(expr,cycle:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run(x); #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::ReturnedStores.new({"modules"=>mods,"constants"=>mods.keys},Set.new).index(dir,nil)
      g = Chain::Graph.new
      id,src = "v:::Shop@price","m:::Shop#run"
      g.add(id,:outside,stop: :outside)
      g.add(src,:return,source:id)
      inv = {id=>[:untyped,nil],src=>cycle ? [:untyped,nil] : [:typed,"::String"]}
      model = scan.apply(Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv))
      fees = model.prices.select { |_,v| v==:review }.keys
      assert_nil model.replay([])[id]
      assert_nil model.replay(fees)[id] if cycle
      model.replay(cycle ? fees+[src] : fees)[id]
    end
  end

  def test_alias_and_exit
    bound = Set["nil","::String"]
    assert_equal bound,trial("a = (@price = unknown); b = a; b").types
    assert_equal bound,trial("if x; return (@price = unknown); end; other").types
    assert_equal bound,trial("@price = x; return x").types
    assert_equal bound,trial("@price &&= unknown").types
    assert_equal Set["nil",[:decision,"m:::Shop#run"]],trial("@price = x; x",cycle:true).types
    assert_nil trial("@price = x; x = other; x")
    assert_nil trial("@price = x; @price")
    assert_nil trial("begin; return (@price = x); ensure; return other; end")
    assert_nil trial("@price = x; return x,other")
    assert_nil trial("if (@price = x); other; end")
    assert_nil trial("@price += x; x")
    assert_nil trial("each { x = other }; @price = x; x")
  end
end
