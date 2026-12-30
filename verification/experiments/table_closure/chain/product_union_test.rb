# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_union"

class ProductUnionTest < Minitest::Test
  OUT = "p:::Shop#buy(item)"
  SOURCE = "p:::Shop#run(input)"

  def build(calls,params: "item",late: Set.new,extra: [])
    source = "class Shop\n def buy(#{params}); item; end\n def run(input, shop)\n#{calls}\n end\nend"
    tree = Prism.parse(source)
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}}}
    scan = Chain::ProductUnion.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[12,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    graph.add(OUT,:pass,stop: :parameter_shape)
    graph.add(SOURCE,:pass,stop: :outside)
    graph.add("p:::Shop#run(shop)",:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],SOURCE=>[:typed,"::String"],"p:::Shop#run(shop)"=>[:typed,"::Shop"]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    scan.apply_union(model,graph,extra)
  end

  def test_one_verified_call_with_additional_possible_inputs
    app = build("buy(input)\nother.buy(3)")
    assert_empty app.replay([])
    proof = app.replay([app.prices.key(:review)]).fetch(OUT)
    assert_equal Set["::String","::Integer"],proof.types
    assert_equal Set[SOURCE],proof.products
    assert_includes proof.assumptions,:input_superset
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_anchor_is_required
    [build("other.buy(1)"),build("each { buy(1) }"),
     build("buy(1)",late: Set[["Shop","buy"]])].each do |app|
      assert_empty app.requirements.fetch(OUT)
    end
  end

  def test_default_and_auxiliary_call
    site = Chain::ProductCallers::Site.new(Prism.parse("buy(item: 3)").value.statements.body.first,true,nil)
    app = build("buy",params: "item: nil",extra: [site])
    assert_equal Set["nil","::Integer"],app.replay([app.prices.key(:review)]).fetch(OUT).types
  end

  def test_unknown_cannot_be_dropped
    ["other.buy(*args)","send(:buy,1)","other.buy(unknown)","buy()"].each do |body|
      assert_empty build("buy(1)\n#{body}").requirements.fetch(OUT)
    end
  end
end
