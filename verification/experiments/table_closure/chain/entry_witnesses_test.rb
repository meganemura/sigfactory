# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_witnesses"
require_relative "iteration_inputs"
require_relative "uncertain_actuals"

class EntryWitnessesTest < Minitest::Test
  ID = "p:::Shop#buy(item)"
  def trial(calls,engine:Chain::EntryWitnesses,wrapper:"yield",late:Set.new)
    code = "class Shop\n def buy(item); end\n def run; #{calls}; end\n def around; #{wrapper}; end\nend"
    tree = Prism.parse(code)
    assert tree.success?
    path = "/runbox/app/shop.rb"
    methods = {"buy"=>[path,2,"buy"],"around"=>[path,4,"around"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = engine.new({"modules"=>mods,"constants"=>["Shop"]},late)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    scan.cohort = Set[ID]
    graph = Chain::Graph.new
    graph.add(ID,:outside,stop: :outside)
    model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
    fees = model.prices.keys-[ID]
    fees.each { |f| assert_empty model.replay(fees-[f]) }
    model.replay(fees)[ID]
  end

  def test_uncertain_actuals
    run = ->(body) { trial(body,engine:Chain::UncertainActuals) }
    proof = run.call("buy(1); other.buy(false)")
    assert_equal Set["::Integer","false"],proof.types
    assert_equal 2,proof.decisions.size
    assert_nil run.call("other.buy(1)")
    assert_nil run.call("buy(1); other.buy(unknown)")
    assert_nil run.call("buy(1); other.buy(*args)")
  end

  def test_iteration
    run = ->(body) { trial("around { #{body} }",engine:Chain::IterationInputs) }
    assert_equal Set["::Integer"],run.call("v=1; buy(v)").types
    assert_equal Set["::Integer","false"],run.call("if flag; v=1; else; v=false; end; buy(v)").types
    assert_nil run.call("v=1 if flag; buy(v)")
    assert_nil run.call("v ||= 1; buy(v)")
    assert_nil run.call("v=1; defer { v=false }; buy(v)")
    assert_nil run.call("v=source; buy(v)")
    assert_nil trial("a=1; around { v=a; buy(v) }",engine:Chain::IterationInputs)
    assert_equal Set["::Integer"],trial("a=1; around { v=(a ? 1 : 2); buy(v) }",engine:Chain::IterationInputs).types
  end

  def test_witness
    proof = trial("around { buy(1) }")
    assert_equal Set["::Integer"],proof.types
    assert_equal 3,proof.decisions.size
    assert_equal Set["nil"],trial("around { |x| buy(x) }").types
    assert_nil trial("around { |x| x=1; buy(x) }")
    assert_nil trial("around { buy(1) }",wrapper:"instance_exec(&block)")
    assert_nil trial("around { buy(1) }",late:Set[["Shop","around"]])
    assert_nil trial("around { unknown { buy(1) } }")
    assert_nil trial("around { buy(1) }; other.buy(2)")
  end
end
