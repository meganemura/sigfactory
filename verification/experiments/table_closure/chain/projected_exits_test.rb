# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "projected_exits"

class ProjectedExitsTest < Minitest::Test
  ID = "m:::Shop#run"
  def trial(expr,late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def run; #{expr}; end\nend")
      methods = {"run"=>["/runbox/app/app/shop.rb",2,"run"],"cost"=>0,"tax"=>0}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::ProjectedExits.new({"modules"=>mods,"constants"=>["Shop"]},late).index(root,nil)
      scan.cohort = Set[ID]
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :call_result)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      fees = model.prices.keys-[ID]
      fees.each { |f| assert_empty model.replay(fees-[f]) }
      model.replay(fees)[ID]
    end
  end

  def test_truth
    assert_equal Set["false","nil","::Integer"],trial("opaque && 1").types
    assert_equal Set["::Integer"],trial("1 || missing").types
    assert_equal Set["::String"],trial("(opaque && false) || 'a'").types
    assert_nil trial("opaque || 1")
    assert_equal 2,trial("cost(1) || tax(2)").decisions.size
    assert_nil trial("cost(1) || tax(2)",late:Set[["Shop","tax"]])
  end

  def test_local_join
    assert_equal 2,trial("if flag; x=cost(1); else; x=tax(2); end; x").decisions.size
    assert_includes trial("x=cost(1) if flag; x").types,"nil"
    assert_nil trial("x=cost(1) if flag; later { x=unknown }; x")
  end

  def test_guarded_read
    proof = trial("if flag && (x=cost(1)); x; else; false; end")
    assert_equal 1,proof.decisions.size
    refute_includes proof.types,"nil"
    assert_includes trial("if flag || (x=cost(1)); x; else; false; end").types,"nil"
  end

  def test_jumps
    assert_equal Set["::Integer","false","nil"],trial("opaque && (return 1)").types
    assert_equal 2,trial("flag ? cost(1) : tax(1)").decisions.size
    assert_equal 1,trial("cost(1) rescue nil").decisions.size
    assert_nil trial("cost(1) rescue missing")
    assert_nil trial("begin; cost(1) || 1; ensure; return false; end")
  end
end
