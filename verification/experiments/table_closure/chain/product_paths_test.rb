# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_paths"

class ProductPathsTest < Minitest::Test
  OUT = "m:::Shop#buy"
  SRC = "p:::Shop#buy(x)"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def result(body,seed: "::String?")
    tree = Prism.parse("class Shop; def buy(x); #{body}; end; end")
    assert tree.success?
    modules = {"Shop"=>{}, "String"=>{"length"=>0}}.to_h do |k,methods|
      [k,{"class"=>true,"objects"=>[k],"methods"=>methods}]
    end
    scan = Chain::ProductPaths.new({"constants"=>modules.keys,"modules"=>modules},Set.new)
    scan.setup(tree.value,[[2,"/shop.rb",0]],PINS)
    graph = Chain::Graph.new
    graph.add(SRC,:pass,stop: :outside)
    graph.add(OUT,:return,stop: :control_flow)
    app = Chain::ProductBaseline.new([graph,[SRC,OUT],[],[],[]],{SRC=>[:typed,seed],OUT=>[:untyped,nil]})
    index = {OUT=>[[graph.rows.fetch(OUT).first,nil]]}
    scan.apply_slices(app,index).replay([])[OUT]
  end

  def test_same_guard_excludes_incompatible_write
    proof = result("if x; v=3; else; v=unknown; end; return v if x; nil")
    assert_equal Set["nil","::Integer"],proof.types
    assert_includes proof.assumptions,:branch_coverage
    assert_nil result("if x; v=3; else; v=unknown; end; x=other; return v if x; nil")
    assert_nil result("if check; v=3; else; v=unknown; end; return v if check; nil")
  end

  def test_receiver_narrowing_is_path_local
    proof = result("return nil unless x; x.length")
    assert_equal Set["nil","::Integer"],proof.types
    assert_equal Set[SRC],proof.products
    assert_nil result("return nil if x; x.length")
    assert_nil result("return nil unless x; x.length",seed: "untyped")
  end

  def test_no_dropped_arms
    assert_equal Set["::Integer","nil"],result("v=3 if x; v").types
    assert_nil result("case x; when 1; 3; else; unknown; end")
    assert_nil result("x && unknown")
    assert_nil result("v=3; alter { v=unknown }; v")
    d = Prism.parse("def buy(x); if x; 1; else; 2; end; end").value.statements.body.first
    assert_nil Chain::BranchSlice.paths(d,limit: 1)
    assert_equal 2,Chain::BranchSlice.paths(d,limit: 2).size
  end
end
