# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_chains"

class ProductChainsTest < Minitest::Test
  SRC = "p:::Shop#buy(item)"
  OUT = "m:::Shop#buy"
  PRICE = "m:::Shop#price"

  def fixture(type: "::Shop",override: false,late: Set.new,second: false)
    code = "class Shop\n def price; other; end\n def buy(item); item.price; end\nend"
    tree = Prism.parse(code).value
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).find { |n| n.name == :price }
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}}
    mods["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],"methods"=>{"price"=>0}} if override
    table = {"constants"=>["Shop"],"modules"=>mods}
    scan = Chain::ProductChains.new(table,late).setup(tree,[[5,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    g.add(SRC,:pass,stop: :no_visible_call)
    g.add(PRICE,:return,stop: :unknown_value)
    g.add(OUT,:return,source: SRC,requires: [:free_result])
    req = [SRC,"price",:local_variable_read_node,nil,0,["price"]]
    site = [req,["::Shop",false,"buy"],[call.receiver.location.start_offset,call.receiver.location.end_offset],
      [[call.location.start_offset,call.location.end_offset]],Set[:unknown]]
    sites = {OUT=>[site]}
    fees = Chain::PathPrice.keys(OUT,0,req,false)
    fees << "review:extra" if second
    fees.each do |fee|
      g.add(OUT,:gate,source: fee)
      g.add(fee,:review,stop: :outside)
    end
    inv = {SRC=>[:typed,type],OUT=>[:untyped,nil],PRICE=>[:untyped,nil]}
    [scan,[g,inv.keys,Set.new,fees.to_set,[]],inv,sites]
  end

  def model(**options)
    scan,*rest = fixture(**options)
    scan.apply_paths(*rest)
  end

  def test_lookup_is_not_a_type
    app = model
    assert_empty app.replay([])
    proof = app.replay([PRICE]).fetch(OUT)
    assert_equal Set[[:decision,PRICE]],proof.types
    assert_equal Set[SRC],proof.products
    assert_includes proof.assumptions,:fixed_definitions
    assert_equal [Set[PRICE]],app.requirements.fetch(OUT)
  end

  def test_unknown_or_different_definition_stops_the_chain
    [model(type: "::Shop | untyped"),model(type: "::Shop | ::Other"),model(type: "top"),
     model(type: "::Shop?"),model(override: true),model(late: Set[["Shop","price"]]),
     model(second: true)].each { |app| assert_empty app.requirements.fetch(OUT) }
  end

  def test_receiver_replays_the_original_review
    scan,row,inv,sites = fixture
    inv[SRC] = [:untyped,nil]
    graph = row.first
    graph.rows[SRC] = []
    graph.add(SRC,:pass,literal: "::Shop")
    graph.add(SRC,:gate,source: "review:input")
    graph.add("review:input",:review,stop: :outside)
    row[3] << "review:input"
    app = scan.apply_paths(row,inv,sites)
    refute app.replay([SRC,PRICE]).key?(OUT)
    assert_equal Set[PRICE,"review:input"],app.replay(["review:input",PRICE]).fetch(OUT).decisions
  end
end

require_relative "product_holdout"

class ProductHoldoutTest < Minitest::Test
  def test_only_flatten_the_outer_union
    assert_equal Set["[ nil, nil ]","nil","bool"],Chain::ProductHoldout.normalize(["nil","[nil, nil] | bool | nil"])
    assert_equal Set["::Array[::String | ::Integer]","nil"],
      Chain::ProductHoldout.normalize(["::Array[::String | ::Integer]?"])
  end
end
