# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_actuals"

class ProductActualsTest < Minitest::Test
  OUT = "p:::Shop#buy(item)"
  SOURCE = "p:::Shop#run(input)"

  def build(calls,params: "item",line: 4,late: Set.new,extra: [])
    source = "class Shop\n def buy(#{params}); item; end\n def run(input, shop)\n#{calls}\n end\nend"
    tree = Prism.parse(source)
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}}}
    scan = Chain::ProductActuals.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[12,"/shop.rb",0]],nil)
    scan.prepare_actuals(extra)
    graph = Chain::Graph.new
    graph.add(OUT,:pass,stop: :parameter_shape)
    graph.add(SOURCE,:pass,stop: :outside)
    graph.add("p:::Shop#run(shop)",:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],SOURCE=>[:typed,"::String"],"p:::Shop#run(shop)"=>[:typed,"::Shop"]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    reason = "the value passed at shop.rb:#{line} is untyped"
    scan.apply_hints(model,graph,{OUT=>reason},[])
  end

  def test_use_every_input_not_only_the_reported_call
    app = build("buy(input)\nbuy(*[2])")
    assert_empty app.replay([])
    proof = app.replay([app.prices.key(:review)]).fetch(OUT)
    assert_equal Set["::String","::Integer"],proof.types
    assert_equal Set[SOURCE],proof.products
    assert_includes proof.assumptions,:all_calls
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_block_captures
    app = build("each { shop.buy(input) }")
    assert_equal Set["::String"],app.replay([app.prices.key(:review)]).fetch(OUT).types
    ["each { buy(input) }","each { |input| shop.buy(input) }","each { |shop| shop.buy(input) }"].each do |body|
      assert_empty build(body).requirements.fetch(OUT)
    end
  end

  def test_default_and_keyword
    app = build("buy(item: input)\nbuy",params: "item: nil")
    assert_equal Set["::String","nil"],app.replay([app.prices.key(:review)]).fetch(OUT).types
  end

  def test_missing_duplicate_or_unchecked_sites
    view = Prism.parse("buy(3)").value.statements.body.first
    site = Chain::ProductCallers::Site.new(view,true,nil)
    [build("buy(input)",extra: [site]),build("buy(input)",line: 3),build("buy(input); buy(1)"),
     build("buy(input)\nother.buy(3)"),build("buy(input)\nbuy(*unknown)"),
     build("buy(input)",late: Set[["Shop","buy"]]),build("buy(input)\nsend(:buy,1)"),
     build("buy(input)\nbuy(unknown)")].each { |m| assert_empty m.requirements.fetch(OUT) }
  end
end
