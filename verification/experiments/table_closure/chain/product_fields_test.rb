# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_fields"

class ProductFieldsTest < Minitest::Test
  OUT = "m:::Shop#receipt"
  FIELD = "v:::Shop@item"
  OTHER = "v:::Branch@item"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def trial(expr,more: "",types: {},late: Set.new)
    tree = Prism.parse("class Shop; #{more}; def receipt; #{expr}; end; end")
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"]},
      "Branch"=>{"class"=>true,"objects"=>["Branch","Shop"]},
      "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}},
      "Integer"=>{"class"=>true,"objects"=>["Integer"]}}
    scan = Chain::ProductFields.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[2,"/shop.rb",0]],PINS)
    graph = Chain::Graph.new
    graph.add(OUT,:return,stop: :local_binding)
    types.each_key { |id| graph.add(id,:write,stop: :outside) }
    inv = types.transform_values { |t| [:typed,t] }.merge(OUT=>[:untyped,nil])
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    app = scan.apply_fields(model,graph,scan.cohorts[:fields])
    fees = app.prices.select { |_,v| v == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_dominating_store_and_read
    proof = trial("@item = 'paid'; @item.length")
    assert_equal Set["::Integer"],proof.types
    assert_equal 2,proof.decisions.size
    assert_includes proof.assumptions,:dominating_write
    assert_includes proof.assumptions,:rbs
    assert_nil trial("@item = 'paid'; change; @item.length")
    assert_nil trial("@item = 'paid' if ready; @item.length")
    assert_nil trial("@item = 'paid'; @item.length",late: Set[["String","length"]])
  end

  def test_all_hosts_and_before_initialization
    proof = trial("@item",types: {FIELD=>"::String",OTHER=>"::Integer"})
    assert_equal Set["nil","::String","::Integer"],proof.types
    assert_equal Set[FIELD,OTHER],proof.products
    assert_includes proof.assumptions,:before_first_write
    assert_nil trial("@item.length",types: {FIELD=>"::String"})
  end

  def test_dynamic_or_uncovered_write
    assert_nil trial("@item",more: "def reset; @item = 2; end")
    assert_nil trial("@item",more: "attr_writer :item",types: {FIELD=>"::String"})
    assert_nil trial("@item",more: "def reset(k); instance_variable_set(k,1); end",types: {FIELD=>"::String"})
  end
end
