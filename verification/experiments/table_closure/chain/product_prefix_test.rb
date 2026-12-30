# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_prefix"

class ProductPrefixTest < Minitest::Test
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
  INPUT = "p:::Shop#buy(items)"
  OUT = "m:::Shop#buy"

  def trial(code,seed: "::Array[::String]",late: Set.new)
    tree = Prism.parse("class Shop; def buy(items); #{code}; end; end").value
    modules = {"Shop"=>{},"Integer"=>{},"String"=>{"length"=>0,"split"=>0},
      "Array"=>{"first"=>0,"reverse"=>0,"size"=>0}}.to_h do |name,methods|
      [name,{"objects"=>[name],"class"=>true,"methods"=>methods}]
    end
    scan = Chain::ProductPrefix.new({"constants"=>modules.keys,"modules"=>modules},late)
    scan.setup(tree,[[2,"/shop.rb",0]],PINS)
    calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).sort_by { |c| c.location.end_offset }
    root = calls.first.receiver
    pos = ->(node) { [node.location.start_offset,node.location.end_offset] }
    req = [INPUT,calls.last.name.to_s,root.type,nil,calls.size-1,calls.map { |c| c.name.to_s }]
    site = [req,["::Shop",false,"buy"],pos.call(root),calls.map(&pos),Set[:unknown]]
    g = Chain::Graph.new
    g.add(INPUT,:pass,stop: :outside)
    g.add(OUT,:return,source: INPUT,requires: [:free_result])
    fees = Chain::PathPrice.keys(OUT,0,req,false)
    fees.each do |fee|
      g.add(OUT,:gate,source: fee)
      g.add(fee,:review,stop: :outside)
    end
    inv = {INPUT=>[:typed,seed],OUT=>[:untyped,nil]}
    m = Chain::ProductBaseline.new([g,inv.keys,[],fees,[]],inv)
    app = scan.apply_prefix(m,g,{OUT=>[site]})
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_substitution_and_nil
    answer = trial("items.reverse.first",seed: "::Array[::String] | ::Array[::Integer]")
    assert_equal Set["::String","::Integer","nil"],answer.types
    assert_equal Set[INPUT],answer.products
    assert_includes answer.assumptions,:verified_prefix
    assert_includes answer.assumptions,:class_substitution
    assert_equal 2,answer.decisions.size
    assert_equal Set["::Integer"],trial("items.reverse.size").types
  end

  def test_unavailable_prefix_or_wrong_continuation
    assert_nil trial("items.reverse.first",seed: "::Array[untyped]")
    assert_nil trial("items.reverse.first",late: Set[["Array","reverse"]])
    assert_nil trial("items.reverse; items.first")
    assert_nil trial("items.reverse.first(1)")
  end
end
