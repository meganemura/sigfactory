# frozen_string_literal: true

require "minitest/autorun"
require_relative "intermediate_calls"

class IntermediateCallsTest < Minitest::Test
  def test_local_container
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true},
      "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0,"first"=>0,"reverse"=>0}}}}
    run = lambda do |body,late = Set.new|
      tree = Prism.parse("class Shop; def run; #{body}; end; end").value
      scan = Chain::IntermediateCalls.new(table,late)
      g = Chain::Graph.new
      g.add("m:::Shop#run",:return,stop: :receiver)
      scan.apply([g],tree,[[2,"/shop.rb",0]],core).first.close["m:::Shop#run"]&.type
    end
    assert_equal "::Integer",run.call("a = [external]; a.reverse.size")
    assert_nil run.call("a = [external]; a.reverse.first")
    assert_nil run.call("a = [external]; a.reverse")
    assert_nil run.call("a = [external]; a.reverse.size",Set[["Array","reverse"]])
    assert_nil run.call("a = flag ? [external] : unknown; a.reverse.size")
  end
end
