# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_reverse"

class ProductReverseTest < Minitest::Test
  OUT = "m:::Shop.buy"
  PRICE = "m:::Shop.price"

  def experiment(expression,late: Set.new,override: false,line: 2,product: false)
    tree = Prism.parse("class Shop\n def self.price; yield; end\n def self.buy; #{expression}; end\nend")
    assert tree.success?
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).find { |n| n.name == :price }
    methods = {"price"=>["/runbox/app/shop.rb",line,"price"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>"],"own"=>methods}}
    if override
      mods["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],
        "itself"=>["<Branch>","<Shop>"],"own"=>{"price"=>["/runbox/app/other.rb",4,"price"]}}
    end
    scan = Chain::ProductReverse.new({"constants"=>mods.keys,"modules"=>mods},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(PRICE,:return,stop: :unknown_value)
    inv = {OUT=>[:untyped,nil],PRICE=>product ? [:typed,"::Integer"] : [:untyped,nil]}
    app = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",true,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    scan.apply_external(app,g,{},OUT=>[[g.rows.fetch(OUT).first,site]])
  end

  def test_return_is_separate_from_review
    m = experiment("price { 1 }")
    fee = m.prices.key(:review)
    refute_nil fee
    assert_empty m.replay([fee])
    assert_empty m.replay([PRICE])
    answer = m.replay([PRICE,fee]).fetch(OUT)
    assert_equal Set[[:decision,PRICE]],answer.types
    assert_equal Set[PRICE,fee],answer.decisions
    assert_includes answer.assumptions,:fixed_definitions
    assert_includes answer.assumptions,:reviewed_dispatch
  end

  def test_constant_dispatch_preserves_product_origin
    m = experiment("Shop.price { 1 }",override: true,product: true)
    assert_empty m.replay([])
    answer = m.replay([m.prices.key(:review)]).fetch(OUT)
    assert_equal Set[PRICE],answer.products
    assert_equal Set["::Integer"],answer.types
  end

  def test_same_name_is_insufficient
    [experiment("price { 1 }",override: true),experiment("price { 1 }",line: 4),
     experiment("price { 1 }",late: Set[["Shop","price"]]),experiment("price { break 2 }"),
     experiment("other.price { 1 }"),experiment("price(1) { 1 }")].each do |m|
      assert_empty m.requirements.fetch(OUT)
    end
  end

  def test_product_receiver_keeps_the_original_path_fee
    tree = Prism.parse("class Shop; def buy(x); x.length; end; end").value
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).first
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"]},
      "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}}}
    pins = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
    scan = Chain::ProductReverse.new({"constants"=>mods.keys,"modules"=>mods},Set.new)
    scan.setup(tree,[[2,"/shop.rb",0]],pins)
    src = "p:::Shop#buy(x)"
    out = "m:::Shop#buy"
    request = [src,"length",:local_variable_read_node,nil,0,["length"]]
    fee = Chain::PathPrice.keys(out,0,request,false).first
    g = Chain::Graph.new
    g.add(src,:pass,stop: :outside)
    g.add(out,:return,source: src,requires: [:free_result])
    g.add(out,:gate,source: fee)
    g.add(fee,:review,stop: :outside)
    inv = {src=>[:typed,"::String"],out=>[:untyped,nil]}
    app = Chain::ProductBaseline.new([g,inv.keys,[],[fee],[]],inv)
    loc = call.location
    site = [request,["::Shop",false,"buy"],nil,[[loc.start_offset,loc.end_offset]]]
    result = scan.apply_external(app,g,{out=>[site]},{})
    assert_empty result.replay([])
    proof = result.replay([fee]).fetch(out)
    assert_equal Set[fee],proof.decisions
    assert_equal Set[src],proof.products
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.assumptions,:rbs
  end
end
