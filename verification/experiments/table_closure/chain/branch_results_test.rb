# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "branch_results"

class BranchResultsTest < Minitest::Test
  def trial(expr,seed:nil,late:Set.new)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run(x); #{expr}; end\nend")
      path = "/runbox/app/app/shop.rb"
      mods = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Ticket"=>{"class"=>true,"objects"=>%w[Ticket Kernel Object],"methods"=>{},"itself"=>["Module"]},
        "Module"=>{"methods"=>{"==="=>0}},
        "Object"=>{"class"=>true},
        "Kernel"=>{"methods"=>{"nil?"=>0}},
        "NilClass"=>{"class"=>true,"objects"=>["NilClass"],"methods"=>{"nil?"=>0}}
      }
      pins = Chain::FixedContracts.allocate
      scan = Chain::BranchResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,pins)
      id = "m:::Shop#run"
      input = "p:::Shop#run(x)"
      g = Chain::Graph.new
      [id,input].each { |k| g.add(k,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([g,[id,input],[],[],[]],{id=>[:untyped,nil],input=>seed ? [:typed,seed] : [:untyped,nil]})
      scan.apply(model).replay([])[id]
    end
  end

  def test_guard
    proof = trial("return 1 unless x; x",seed:"::Ticket?")
    assert_equal Set["::Integer","::Ticket"],proof.types
    assert_equal Set["p:::Shop#run(x)"],proof.products
    assert_equal Set["nil","false","::Integer"],trial("if x; 1; else; x; end").types
    assert_nil trial("return 1 unless x; x = unknown; x",seed:"::Ticket?")
    assert_nil trial("if x; list.each { x = nil }; x; end",seed:"::Ticket?")
    assert_nil trial("return unless x; binding; x",seed:"::Ticket?")
  end

  def test_short_circuit_and_scope
    assert_equal Set["nil","false","::Ticket"],trial("x && x",seed:"::Ticket?").types
    assert_nil trial("if x; 1; end; x",seed:"::Ticket?")
    assert_nil trial("x = unknown if x; x",seed:"::Ticket?")
    assert_nil trial("if x; foo; else; x = 1; x; end")
  end

  def test_dynamic_tests
    expr = "x.nil? ? 1 : x"
    assert_equal Set["::Integer","::Ticket"],trial(expr,seed:"::Ticket?").types
    assert_nil trial(expr,seed:"::Ticket?",late:Set[["Ticket","nil?"]])
    expr = "case x; when Ticket; x; else; nil; end"
    assert_equal Set["nil","::Ticket"],trial(expr).types
    assert_nil trial(expr,late:Set[["Module","==="]])
    assert_nil trial("case x; when Ticket; x = unknown; x; end")
    assert_nil trial("case x; when Ticket, Other; x; end")
  end
end
