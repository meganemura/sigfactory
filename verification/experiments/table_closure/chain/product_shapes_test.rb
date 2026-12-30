# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_shapes"

class ProductShapesTest < Minitest::Test
  OUT = "m:::Shop#package"
  INPUT = "p:::Shop#package(item)"

  def run_shape(expr,type: "::String",pins: nil)
    tree = Prism.parse("class Shop; def package(item); #{expr}; end; end")
    assert tree.success?
    table = {"modules"=>{"Shop"=>{"objects"=>["Shop"],"class"=>true},
      "Integer"=>{"objects"=>["Integer"],"class"=>true},
      "String"=>{"objects"=>["String"],"class"=>true,"methods"=>{"length"=>0}}},"constants"=>["Shop"]}
    scan = Chain::ProductShapes.new(table,Set.new).setup(tree.value,[[2,"/shop.rb",0]],pins)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :container)
    g.add(INPUT,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],INPUT=>[:typed,type]}
    model = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    after = scan.apply_shapes(model,g,[])
    return after if pins
    after.replay([])[OUT]
  end

  def test_nested_product_and_branch
    proof = run_shape("x = item ? item : 1; {box: [x, nil]}")
    assert_equal Set["::Hash[::Symbol, ::Array[::Integer | ::String | nil]]"],proof.types
    assert_equal Set[INPUT],proof.products
    assert_includes proof.assumptions,:fresh_composite
  end

  def test_component_keeps_call_price_and_signature
    pins = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
    model = run_shape("[item.length]",pins: pins)
    assert_empty model.replay([])
    proof = model.replay([model.prices.key(:review)]).fetch(OUT)
    assert_equal Set["::Array[::Integer]"],proof.types
    assert_equal Set[INPUT],proof.products
    assert_includes proof.assumptions,:rbs
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_capacity_stays_outside_replay
    original = Chain::Graph.new
    original.add(OUT,:return,stop: :container)
    app = Chain::ProductBaseline.new([original,[OUT],[],[],[]],{OUT=>[:untyped,nil]})
    bounds = Chain::ProductShapes.next_bounds([app],[{blocks: Set[OUT],fields: Set.new}])
    assert_equal 1,bounds[:blocks][:ceiling]
    assert_equal 0,bounds[:fields][:ceiling]
    assert_empty app.requirements.fetch(OUT)
    assert_empty app.replay([])
  end

  def test_whole_exits
    assert_equal Set["::Array[::Integer]","nil"],run_shape("return [1] if item; nil").types
    assert_equal Set["::Array[::Integer]"],run_shape("x = [1]; y = x; y").types
  end

  def test_reject_escape_and_unknown_components
    ["x = [1]; y = x; y << item; x","x = [1]; change(x); x",
     "[*item]","{**item}","[unknown]","[]","[1, {}]","@cache = [1]"].each do |expr|
      assert_nil run_shape(expr),expr
    end
    %w[untyped top ::Object void].each { |type| assert_nil run_shape("[item]",type: type) }
  end
end
