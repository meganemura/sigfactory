# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "explicit_reviews"

class ExplicitReviewsTest < Minitest::Test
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
      scan = Chain::ExplicitReviews.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,nil)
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

  def test_constant
    assert_includes trial("Item.cost").assumptions,:explicit_review
    assert_nil trial("Item.cost",late:Set[["Item","cost"]])
    assert_nil trial("other.cost")
    assert_nil trial("Item.cost",gate:true)
  end

  def test_factory
    assert_includes trial("::Item.new.cost",instance:true).assumptions,:ordinary_new
    assert_nil trial("::Item.new.cost",instance:true,factory:true)
    assert_nil trial("::Item.new.cost",instance:true,late:Set[["Class","new"]])
  end
end
