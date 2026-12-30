# frozen_string_literal: true

require "minitest/autorun"
require_relative "library_obligations"

class LibraryObligationsTest < Minitest::Test
  def trial(expr,override:false,late:Set.new,typed:true)
    tree = Prism.parse("class Shop\n def run(x); #{expr}; end\nend")
    assert tree.success?
    modules = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Object Kernel],
      "methods"=>{"run"=>["/runbox/app/shop.rb",2,"run"]}},
      "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0,"strip"=>0}},
      "Object"=>{"methods"=>{}},"Kernel"=>{"methods"=>{"to_s"=>0}}}
    modules["Label"] = {"class"=>true,"objects"=>%w[Label String],
      "methods"=>{"length"=>["/runbox/app/shop.rb",7,"length"]}} if override
    @core ||= Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    scan = Chain::LibraryObligations.new({"constants"=>modules.keys,"modules"=>modules},late,@core)
    scan.prepare(tree.value,[[3,"/shop.rb",0]])
    id,src = "m:::Shop#run","p:::Shop#run(x)"
    graph = Chain::Graph.new
    [id,src].each { |k| graph.add(k,:outside,stop: :receiver) }
    inv = {id=>[:untyped,nil],src=>typed ? [:typed,"::String"] : [:untyped,nil]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    copy = scan.apply(model,[id])
    fees = copy.prices.select { |_,v| v==:review }.keys
    fees.each { |fee| assert_nil copy.replay(fees-[fee])[id] }
    [copy.replay(fees)[id],fees.size,scan.audit[id]]
  end

  def test_chain
    proof,count,reason = trial("y=x.strip; y.length")
    assert proof,reason.inspect
    assert_equal 2,count
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.products,"p:::Shop#run(x)"
    assert_includes proof.assumptions,:rbs
    assert_nil trial("x.length",typed:false).first
    assert_nil trial("x.length",override:true).first
    assert_nil trial("x.length",late:Set[["String","length"]]).first
    assert_nil trial("x.length(1)").first
    assert_nil trial("x.length { break 1 }").first
    assert_nil trial("flag ? x.length : unknown").first
  end
end
