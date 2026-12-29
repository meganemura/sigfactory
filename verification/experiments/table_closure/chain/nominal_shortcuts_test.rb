# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_shortcuts"

class NominalShortcutsTest < Minitest::Test
  def result(body)
    tree = Prism.parse("class Shop; def run; #{body}; end; end")
    assert tree.success?
    table = {"constants"=>[], "modules"=>{"String"=>{"objects"=>["String"],"methods"=>{"size"=>0}}}}
    scan = Chain::NominalShortcuts.new(table,Set.new)
    graph = Chain::Graph.new
    graph.add("m:::Shop#run",:return,stop: :complex_call)
    rbs = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    scan.apply([graph],tree.value,[],rbs)
    scan.facts["m:::Shop#run"]
  end

  def test_safe_send
    assert_equal Set["nil"],result("nil&.unknown")
    assert_equal Set["::Integer","nil"],result('x = ok ? "a" : nil; x&.size')
    assert_nil result("input&.size")
    assert_nil result("false&.unknown")
  end

  def test_writers
    assert_equal Set["::String"],result('item.name = "hat"')
    assert_equal Set["::Integer"],result("item[0] = 1")
    assert_equal Set["nil"],result("nil&.name = unknown")
    assert_equal Set["nil","::Integer"],result('x = ok ? "a" : nil; x&.price = 1')
    assert_nil result("item.price = unknown")
    assert_nil result("item&.price = 1")
  end
end
