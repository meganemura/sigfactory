# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "tail_reviews"

class TailReviewsTest < Minitest::Test
  def trial(expr,late:Set.new,override:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\n def cost; 1; end\nend")
      path = "/runbox/app/app/shop.rb"
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
        "run"=>[path,2,"run"],"cost"=>[path,3,"cost"]}}}
      mods["Sub"]={"class"=>true,"objects"=>%w[Sub Shop],"methods"=>{"cost"=>0}} if override
      scan = Chain::TailReviews.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      id,source = "m:::Shop#run","m:::Shop#cost"
      g = Chain::Graph.new
      g.add(id,:return,source:source,requires:[:dispatch,:lexical_self])
      g.add(source,:outside,stop: :unknown)
      m = Chain::ProductBaseline.new([g,[id,source],[],[],[]],{id=>[:untyped,nil],source=>[:untyped,nil]})
      copy = scan.apply(m)
      assert_nil m.replay([source])[id]
      assert_nil copy.replay([])[id]
      copy.replay([source])[id]
    end
  end

  def test_scope
    assert_includes trial("self.cost").assumptions,:fixed_definitions
    assert_nil trial("cost",override:true)
    assert_nil trial("cost",late:Set[["Shop","cost"]])
    assert_nil trial("other.cost")
    assert_nil trial("return 1 if flag; cost")
  end
end
