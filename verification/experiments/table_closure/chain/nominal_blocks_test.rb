# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_blocks"

class NominalBlocksTest < Minitest::Test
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
