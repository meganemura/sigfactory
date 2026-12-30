# frozen_string_literal: true

require "minitest/autorun"
require_relative "parameter_reviews"

class ParameterReviewsTest < Minitest::Test
  def trial(calls,name:"buy",late:Set.new)
    parsed = Prism.parse("class Shop\n def #{name}(x,y); end\n def run(a); #{calls}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class"],"own"=>{},
      "methods"=>{name=>["/runbox/app/shop.rb",2,name]}}, "Class"=>{"methods"=>{"new"=>0}}}
    scan = Chain::ParameterReviews.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    ids = %w[x y].map { |v| "p:::Shop##{name}(#{v})" }
    ids.zip(["::Integer","false"]).each { |id,t| graph.add(id,:pass,literal:t,requires:%i[all_calls dispatch]) }
    inv = ids.to_h { |id| [id,[:untyped,nil]] }
    model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],inv))
    assert_equal 1,scan.packets.size
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_empty model.replay([])
    @fees = fees
    coverage = fees.grep(/coverage/)
    assert_equal ids.sort,model.replay(coverage).keys.sort unless coverage.empty?
    ids.map { |id| model.replay(fees)[id]&.types }
  end

  def test_charge_coverage
    assert_equal [Set["::Integer"],Set["false"]],trial("buy(1,false)")
    assert_equal ['dispatch:["m:::Shop#buy","coverage"]'],@fees.grep(/coverage/)
    trial("buy(1,false)",late:Set[["Shop","buy"]])
    assert_empty @fees.grep(/coverage/)
    trial("buy(1,false); buy('x',true)")
    assert_empty @fees.grep(/coverage/)
  end
end
