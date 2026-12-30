# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "outer_reviews"

class OuterReviewsTest < Minitest::Test
  def trial(expr,late:Set.new,override:false,repeated:false,stale:false,keep:false,eigen:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      prefix = eigen ? "self." : ""
      File.write("#{root}/app/shop.rb","class Shop\n def #{prefix}run; #{expr}; end\n def #{prefix}cost; 1; end\nend")
      path = "/runbox/app/app/shop.rb"
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
        "run"=>[path,2,"run"],"cost"=>[path,3,"cost"]}}}
      mods["Sub"]={"class"=>true,"objects"=>%w[Sub Shop],"methods"=>{"cost"=>0}} if override
      if eigen
        mods["Shop"]["itself"] = ["<Shop>"]
        mods["Shop"]["own"] = mods["Shop"].delete("methods")
      end
      scan = Chain::OuterReviews.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      id,source = "m:::Shop#run","m:::Shop#cost"
      id,source = "m:::Shop.run","m:::Shop.cost" if eigen
      g = Chain::Graph.new
      g.add(id,:return,literal:"nil") unless repeated
      g.add(id,:return,source:source,requires:%i[reviewed_dispatch fixed_definitions])
      gates = (repeated ? 2 : 1).times.map { |i| "dispatch:"+JSON.generate([id,"outer",stale ? i+1 : i]) }
      gates << "review:intermediate" if keep
      gates.each { |t| g.add(id,:gate,source:t) }
      g.add(source,:outside,stop: :unknown)
      m = Chain::ProductBaseline.new([g,[id,source],[],gates,[]],{id=>[:untyped,nil],source=>[:untyped,nil]})
      copy = scan.apply(m)
      assert_nil m.replay([source])[id]
      assert_nil copy.replay([])[id]
      copy.replay([source])[id]
    end
  end

  def test_alignment
    assert_includes trial("flag ? cost : self.cost",repeated:true).assumptions,:outer_review
    assert_includes trial("return cost if flag; nil",eigen:true).types,"nil"
    assert_nil trial("flag ? cost : nil",stale:true)
    assert_nil trial("flag ? cost : nil",keep:true)
    assert_nil trial("flag ? cost : nil",override:true)
    assert_nil trial("flag ? cost : nil",late:Set[["Shop","cost"]])
    assert_nil trial("flag ? cost : other.cost",repeated:true)
    assert_nil trial("flag ? cost : nil",repeated:true)
    assert_nil trial("flag ? cost { break 3 } : nil")
  end
end
