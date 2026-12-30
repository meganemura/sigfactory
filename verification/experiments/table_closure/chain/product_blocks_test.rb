# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_blocks"

class ProductBlocksTest < Minitest::Test
  OUT = "m:::Shop#package"
  INPUT = "p:::Shop#package(items)"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def run_block(expr,type: "::Array[::String]",body: "yield 2",params: "",late: Set.new)
    tree = Prism.parse("class Shop\n def send_item(#{params}); #{body}; end\n def package(items); #{expr}; end\nend")
    assert tree.success?
    table = {"modules"=>{"Shop"=>{"objects"=>["Shop"],"class"=>true,
      "methods"=>{"send_item"=>["/runbox/app/shop.rb",2,"send_item"]}},
      "Array"=>{"objects"=>["Array"],"class"=>true,"methods"=>{"map"=>0,"each"=>0,"find"=>0}},
      "Integer"=>{"objects"=>["Integer"],"class"=>true},
      "String"=>{"objects"=>["String"],"class"=>true,"methods"=>{"length"=>0}}},"constants"=>["Shop"]}
    scan = Chain::ProductBlocks.new(table,late).setup(tree.value,[[5,"/shop.rb",0]],PINS)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(INPUT,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],INPUT=>[:typed,type]}
    model = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    app = scan.apply_blocks(model,g,scan.cohorts[:blocks])
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_return_variable_and_nested_send
    proof = run_block("items.map { |item| item.length }")
    assert_equal Set["::Array[::Integer]"],proof.types
    assert_equal Set[INPUT],proof.products
    assert_equal 2,proof.decisions.size
    assert_includes proof.assumptions,:rbs
    assert_includes proof.assumptions,:fixed_definitions
  end

  def test_empty_iteration_keeps_declared_result
    assert_equal Set["::Array[::String]"],run_block("items.each { |item| 1 }").types
    assert_equal Set["::String","nil"],run_block("items.find { |item| true }").types
    assert_equal Set["::Array[::Integer | nil]"],run_block("items.map { |item| 1 if item }").types
  end

  def test_application_yield
    proof = run_block("send_item { |x| x }",body: "if condition; yield 2; else; nil; end")
    assert_equal Set["::Integer","nil"],proof.types
    refute_includes proof.assumptions,:rbs
    assert_nil run_block("send_item { |x| x }",body: "yield mystery")
  end

  def test_pass_actual_into_yield
    proof = run_block("send_item(items) { |x| x }",params: "v",body: "yield v",type: "::String")
    assert_equal Set["::String"],proof.types
    assert_equal Set[INPUT],proof.products
    assert_nil run_block("send_item(items) { |x| x }",params: "v",body: "yield v",type: "untyped")
    assert_nil run_block("items.each { |x| items.clear }")
  end

  def test_unknown_and_control_exits
    ["break 1","next 1","return 1","x = 3","missing"].each do |body|
      assert_nil run_block("items.map { |x| #{body} }")
    end
    assert_nil run_block("items.map { |x| x }",type: "::Array[untyped]")
    assert_nil run_block("items.map { |x| x }",late: Set[["Array","map"]])
  end
end
