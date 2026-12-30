# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_expression"

class ProductExpressionTest < Minitest::Test
  SRC = "p:::Shop#buy(x)"
  OUT = "m:::Shop#buy"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def proof(body,seed: "::String?",late: Set.new)
    tree = Prism.parse("class Shop; def buy(x); #{body}; end; end").value
    call = ResponseRoute.nodes(tree).grep(Prism::DefNode).first.body.body.last
    mods = {"Shop"=>{}, "String"=>{"length"=>0}, "Integer"=>{"times"=>0}}.to_h do |name,methods|
      [name,{"class"=>true,"objects"=>[name],"methods"=>methods}]
    end
    scan = Chain::ProductExpression.new({"constants"=>mods.keys,"modules"=>mods},late)
    scan.setup(tree,[[2,"/shop.rb",0]],PINS)
    g = Chain::Graph.new
    g.add(SRC,:pass,stop: :outside)
    g.add(OUT,:return,stop: :complex_call)
    model = Chain::ProductBaseline.new([g,[SRC,OUT],[],[],[]],{SRC=>[:typed,seed],OUT=>[:untyped,nil]})
    site = [["::Shop",false,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    index = {OUT=>[[g.rows.fetch(OUT).first,site]]}
    scan.apply_external(model,nil,{},index).replay([])[OUT]
  end

  def test_nil_arm_and_unknown_arm
    answer = proof("x&.length")
    assert_equal Set["nil","::Integer"],answer.types
    assert_equal Set[SRC],answer.products
    assert_nil proof("x&.length",seed: "untyped")
    assert_nil proof("x&.length",late: Set[["String","length"]])
  end

  def test_assignment_does_not_return_the_setter_result
    assert_equal Set["::Integer"],proof("x.cost = 3").types
    assert_equal Set["::Integer","nil"],proof("x&.cost = 3").types
    assert_nil proof("x.cost = other")
  end

  def test_fixed_block_return_excludes_break
    result = proof("3.times { 1 }")
    assert_equal Set["::Integer"],result.types
    assert_includes result.assumptions,:rbs
    assert_nil proof("3.times { break 'stop' }")
    assert_nil proof("3.times { 1 }",late: Set[["Integer","times"]])
  end
end
