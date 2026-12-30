# frozen_string_literal: true

require "minitest/autorun"
require_relative "shape_independent"

class ShapeIndependentTest < Minitest::Test
  OUT = "m:::Shop.buy"
  PRICE = "m:::Shop.price"

  def experiment(expression,late: Set.new,override: false,line: 2,product: false)
    tree = Prism.parse("class Shop\n def self.price; yield; end\n def self.buy; #{expression}; end\nend")
    assert tree.success?
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).find { |n| n.name == :price }
    methods = {"price"=>0}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>"],"own"=>methods}}
    if override
      mods["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],
        "itself"=>["<Branch>","<Shop>"],"own"=>{"price"=>["/runbox/app/other.rb",4,"price"]}}
    end
    scan = Chain::ShapeIndependent.new({"constants"=>mods.keys,"modules"=>mods},late)
    pins = Chain::FixedContracts.allocate
    pins.define_singleton_method(:universal_contract) { |*_| [Set["::Integer","::String"],["sig"]] }
    scan.setup(tree.value,[[5,"/shop.rb",0]],pins)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(PRICE,:return,stop: :unknown_value)
    inv = {OUT=>[:untyped,nil],PRICE=>product ? [:typed,"::Integer"] : [:untyped,nil]}
    app = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",true,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    scan.apply_external(app,g,{},OUT=>[[g.rows.fetch(OUT).first,site]])
  end

  def test_arms
    pins = Chain::FixedContracts.allocate
    parse = ->(text) { RBS::Parser.parse_method_type(text) }
    a = parse.call("() -> ::Integer")
    b = parse.call("(::Integer) -> ::String?")
    assert_equal Set["::Integer","::String","nil"],pins.all_returns([a,b],Set.new)
    assert_equal Set["::Integer","nil"],pins.all_returns([a],Set[a])
    assert_nil pins.all_returns([a,parse.call("(untyped) -> ::Integer")],Set.new)
    assert_nil pins.all_returns([a,parse.call("[A] (A) -> A")],Set.new)
  end

  def test_dispatch
    m = experiment("price(*args) { 1 }")
    assert_empty m.replay([])
    proof = m.replay([m.prices.key(:review)]).fetch(OUT)
    assert_equal Set["::Integer","::String"],proof.types
    assert_includes proof.assumptions,:rbs
    assert_empty experiment("price { break 2 }").requirements.fetch(OUT)
    assert_empty experiment("price { 1 }",late:Set[["Shop","price"]]).requirements.fetch(OUT)
  end
end
