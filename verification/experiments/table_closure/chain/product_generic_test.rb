# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_generic"

class ProductGenericTest < Minitest::Test
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
  SRC = "p:::Shop#buy(items)"
  OUT = "m:::Shop#buy"

  def body(code,seed: "::Array[::String]",late: Set.new)
    tree = Prism.parse("class Shop; def buy(items); #{code}; end; end").value
    modules = {"Shop"=>{}, "String"=>{"length"=>0},
      "Array"=>{"first"=>0,"last"=>0,"reverse"=>0,"pop"=>0}}.to_h do |name,methods|
      [name,{"objects"=>[name],"class"=>true,"methods"=>methods}]
    end
    scan = Chain::ProductGeneric.new({"constants"=>modules.keys,"modules"=>modules},late)
    scan.setup(tree,[[2,"/shop.rb",0]],PINS)
    graph = Chain::Graph.new
    graph.add(SRC,:pass,stop: :outside)
    graph.add(OUT,:return,stop: :receiver)
    graph.add(OUT,:gate,source: "review:inner")
    graph.add("review:inner",:review,stop: :outside)
    inv = {SRC=>[:typed,seed],OUT=>[:untyped,nil]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],["review:inner"],[]],inv)
    scan.evaluate_body(model,graph)
  end

  def test_class_variable_and_implicit_nil
    model = body("items.reverse.first")
    fees = model.prices.select { |_,value| value == :review }.keys
    assert_empty model.replay([])
    result = model.replay(fees).fetch(OUT)
    assert_equal Set["::String","nil"],result.types
    assert_equal Set[SRC],result.products
    assert_includes result.assumptions,:rbs
    fees.each { |fee| assert_empty model.replay(fees-[fee]) }
    with_count = PINS.generic_result("Array",false,"first","::Array[::String]",["::Integer"],[],false)
    assert_equal ["::Array[::String]"],with_count.first.map(&:to_s)
  end

  def test_all_branches_and_unknowns
    app = body("return 1 if flag; items.last")
    assert_equal Set["::Integer","::String","nil"],app.replay(app.prices.select { |_,kind| kind == :review }.keys).fetch(OUT).types
    [body("items.first",seed: "::Array[untyped]"),
     body("items.first",late: Set[["Array","first"]]),
     body("return mystery if flag; items.last")].each do |m|
      assert_empty m.requirements.fetch(OUT)
    end
  end

  def test_super_can_come_from_a_host
    tree = Prism.parse("module Sales; def buy(items); end; end").value
    mods = {"Shop"=>{"objects"=>["Shop","Sales","Base"]},
      "Sales"=>{"objects"=>["Sales"]},"Base"=>{"methods"=>{"buy"=>0}}}
    id = "p:::Sales#buy(items)"
    graph = Chain::Graph.new
    graph.add(id,:pass,stop: :no_visible_call)
    app = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
    [Set.new,Set[["Base","buy"]]].each_with_index do |late,i|
      scan = Chain::InheritedCapacity.new({"modules"=>mods,"constants"=>mods.keys},late)
      scan.scan(tree)
      assert_equal [:parent,:absent][i],scan.trial(app).last.fetch(id)
    end
    assert_empty app.replay([])
  end
end
