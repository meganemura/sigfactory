# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "alias_reviews"

class AliasReviewsTest < Minitest::Test
  def trial(expr,instance:false,factory:false,late:Set.new,gate:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      prefix = instance ? "" : "self."
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend\nclass Item\n def #{prefix}cost; 1; end\nend")
      path = "/runbox/app/app/shop.rb"
      mods = {"Object"=>{"methods"=>{}},"Class"=>{"methods"=>{"new"=>0}},
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Item"=>{"class"=>true,"objects"=>%w[Item Object],"itself"=>%w[<Item> Class],"own"=>{},"methods"=>{}}}
      mods["Item"][instance ? "methods" : "own"]["cost"] = [path,5,"cost"]
      mods["Item"]["own"]["new"] = 0 if factory
      scan = Chain::AliasReviews.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,nil)
      id,src = "m:::Shop#run",instance ? "m:::Item#cost" : "m:::Item.cost"
      g = Chain::Graph.new
      g.add(id,:return,source:src,requires:%i[dispatch lexical_self constant_identity])
      g.add(id,:gate,source:"review:other") if gate
      g.add(src,:outside,stop: :unknown)
      inv = {id=>[:untyped,nil],src=>[:untyped,nil]}
      m = Chain::ProductBaseline.new([g,[id,src],[],["review:other"],[]],inv)
      copy = scan.apply(m)
      assert_nil m.replay([src])[id]
      assert_nil copy.replay([])[id]
      copy.replay([src])[id]
    end
  end

  def test_aliases
    assert_includes trial("a = Item; b = a; b.cost").assumptions,:alias_review
    assert_includes trial("a = Item.new; a.cost",instance:true).assumptions,:ordinary_new
    assert_nil trial("a = Item.new; a.cost",instance:true,factory:true)
    assert_nil trial("a = Item if flag; a.cost")
    assert_nil trial("a = Item; a = unknown if flag; a.cost")
    assert_nil trial("a = Item; f { a = other }; a.cost")
    assert_nil trial("a = Item; a.cost",gate:true)
    assert_nil trial("a = Item; a.cost",late:Set[["Item","cost"]])
  end
end
