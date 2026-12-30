# frozen_string_literal: true

require "minitest/autorun"
require_relative "site_reviews"

class SiteReviewsTest < Minitest::Test
  def trial(calls,terms,late:Set.new)
    tree = Prism.parse("class Shop\n def buy(x); end\n def run; #{calls}; end\n def cost; 1; end\nend")
    assert tree.success?
    methods = {"buy"=>["/runbox/app/shop.rb",2,"buy"],"cost"=>["/runbox/app/shop.rb",4,"cost"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::SiteReviews.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    id,src = "p:::Shop#buy(x)","m:::Shop#cost"
    terms.each do |t|
      graph.add(id,:pass,literal:t,source:t ? nil : src,requires:%i[all_calls dispatch])
    end
    graph.add(src,:outside,stop: :outside)
    ids = [id,src]
    model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |k| [k,[:untyped,nil]] }))
    gates = model.graph.rows[id].select { |e| e.kind==:gate }.map(&:source)
    gates.each { |fee| assert_nil model.replay((gates-[fee])+[src])[id] }
    assert model.replay(gates+[src])[id]
    assert_nil model.replay(gates)[id] if terms.include?(nil)
    gates
  end

  def test_partial
    coverage = 'dispatch:["m:::Shop#buy","coverage"]'
    assert_equal [coverage],trial("buy(cost)",[nil])
    refute_includes trial("buy(cost)",[nil],late:Set[["Shop","cost"]]),coverage
    assert_equal ['dispatch:["p:::Shop#buy(x)",0]',coverage],
      trial("buy(1); f { buy(false) }",["false","::Integer"])
    refute_includes trial("buy(1); f { buy(1) }",["::Integer"]),coverage
    refute_includes trial("buy(1); buy(false)",["::Integer"]),coverage
  end
end
