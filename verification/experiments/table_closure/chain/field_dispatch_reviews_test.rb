# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "field_dispatch_reviews"

class FieldDispatchReviewsTest < Minitest::Test
  def trial(expr,late:Set.new,override:false,external:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\n def cost; 1; end\nend")
      path = "/runbox/app/app/shop.rb"
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
        "run"=>[path,2,"run"],"cost"=>[path,3,"cost"]}}}
      mods["Sub"]={"class"=>true,"objects"=>%w[Sub Shop],"methods"=>{"cost"=>0}} if override
      scan = Chain::FieldDispatchReviews.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      id,source = "v:::Shop@price","m:::Shop#cost"
      source = 'external:[["::Shop",false,"cost"],null]' if external
      g = Chain::Graph.new
      g.add(id,:write,source:source,requires:%i[dispatch lexical_self all_stores field_identity after_initialization])
      g.add(source,:outside,stop: :unknown)
      m = Chain::ProductBaseline.new([g,external ? [id] : [id,source],external ? [source] : [],[],[]],{id=>[:untyped,nil],source=>[:untyped,nil]})
      copy = scan.apply(m)
      assert_nil m.replay([source])[id]
      assert_nil copy.replay([])[id]
      copy.replay([source])[id]
    end
  end

  def test_all_hosts
    assert trial("@price = cost",external:true)
    assert_nil trial("@price = cost",external:true,override:true)
    proof = trial("@price = cost")
    assert_empty %i[all_stores field_identity after_initialization fixed_definitions]-proof.assumptions.to_a
    assert_nil trial("@price = cost",override:true)
    assert_nil trial("@price = cost",late:Set[["Shop","cost"]])
    assert_nil trial("@price = cost; @price = cost")
    assert_nil trial("@price = other.cost")
    assert_nil trial("later { @price = cost }")
  end
end
