# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_blocks"

class NominalBlocksTest < Minitest::Test
  def shop(body,call = "process(1) { 9 }",trial: false)
    text = "class Shop\n def process(x, &callback); #{body}; end\n def run; #{call}; end\nend"
    tree = Prism.parse(text)
    assert tree.success?
    table = {"constants"=>[], "modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"process"=>["/runbox/app/shop.rb",2,"process"]}}}}
    scan = Chain::NominalBlocks.new(table,Set.new)
    scan.trial_yield_results = trial
    graph = Chain::Graph.new
    graph.add("m:::Shop#run",:return,stop: :complex_call)
    scan.apply([graph],tree.value,[[4,"/shop.rb",0]],nil)
    scan.facts["m:::Shop#run"]
  end

  def test_discarded_arm_calls
    assert_equal Set["::Integer","nil"],shop("yield","if ok; process(1) { true }; 2; end")
    assert_equal Set["::Integer"],shop("yield","case x; when 1; process(1) { true }; end; 2")
    assert_nil shop("yield","unless ok; process(1) { true }; end")
    assert_nil shop("yield","if ok; process(1) { return false }; end; 2")
    assert_nil shop("yield","x = 1; if ok; process(1) { x = false }; end; x")
  end

  def test_block_scope
    assert_equal Set["::Integer"],shop("yield","process(1) { tmp = false }; 2")
    assert_equal Set["::Integer"],shop("yield","x = 1; process(1) { |;x| x = false }; 2")
    assert_equal Set["::String"],shop('yield; "ok"',"process(1) { |v| v = 2 }")
    assert_nil shop('yield; "ok"',"x = 1; process(1) { x = 2 }")
    assert_nil shop("yield","process(1) { @x = 2 }; 2")
    assert_nil shop("yield","x = 1; process(1) { x, y = pair }; 2")
  end

  def test_predicate_call


    assert_equal Set["::Integer","::String"],shop("yield",'if process(1) { true }; 1; else; "x"; end')
    assert_equal Set["::Integer","nil"],shop("yield","2 unless process(1) { false }")
    assert_equal Set["::Integer","nil"],shop("yield","case process(1) { true }; when true; 2; end")
    assert_nil shop("yield","2 if process(1) { return false }")
    assert_nil shop("yield","x = 1; x if process(1) { x = false }")
  end

  def test_discarded_call

    assert_equal Set["::Integer"],shop("yield","process(1) { 9 }; 2")
    assert_nil shop("yield","process(1) { return false }; 2")
    assert_nil shop("yield","x = 1; process(1) { x = false }; x")
  end

  def test_yield_trial

    assert_equal Set["::Integer"],shop("yield",trial: true)
    assert_equal Set["::Integer","::String"],shop('return yield if x; "done"',trial: true)
    assert_equal Set["::Integer","nil"],shop("yield","process(1) { 1 if ok }",trial: true)
    assert_nil shop("yield","process(1) { next false if ok; 1 }",trial: true)
    assert_nil shop("yield","process(1) { |v| v }",trial: true)
    assert_nil shop("yield","process(1) { break 2 }",trial: true)
    assert_nil shop("yield")
  end

  def test_ignored_block_value
    assert_equal Set["::String"],shop('yield; "done"')
    assert_equal Set["::String","nil"],shop('return if yield; "done"')
    assert_nil shop("yield")
    assert_nil shop("callback.call")
    assert_nil shop('return yield if x; "done"')
    assert_nil shop('yield; "done"', "process(1) { break 2 }")
    assert_nil shop('yield; "done"', "process { 2 }")
  end
  def infer(body)
    tree = Prism.parse("class Shop; def sales; #{body}; end; end")
    assert tree.success?
    table = {"constants"=>[], "modules"=>{"Array"=>{"objects"=>["Array"],
      "methods"=>{"count"=>0,"map"=>0}}}}
    scan = Chain::NominalBlocks.new(table,Set.new)
    graph = Chain::Graph.new
    graph.add("m:::Shop#sales",:return,stop: :complex_call)
    rbs = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    scan.apply([graph],tree.value,[],rbs)
    scan.facts["m:::Shop#sales"]
  end

  def test_independent_result
    assert_equal Set["::Integer"],infer("[1].count { |item| item }")
    assert_nil infer("[1].count { break false }")
    assert_nil infer("[1].count { return nil }")
    assert_nil infer("[1].count { @sales = 3 }")
    assert_nil infer("[1].map { |item| item }")
    assert_nil infer("[1].count(&callback)")
  end
end
