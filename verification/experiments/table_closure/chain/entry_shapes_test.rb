# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_shapes"

class EntryShapesTest < Minitest::Test
  def classify(form,*calls)
    params = Prism.parse("def total(#{form}); end").value.statements.body.first.parameters
    bindings = calls.map { |src| Chain::Binding.match(params,Prism.parse(src).value.statements.body.first) }
    Chain::EntryShapes.classify(params.compact_child_nodes.first,bindings).last
  end

  def test_omission_and_explicit_supply
    assert_equal :only_omitted,classify("tax: 1","total")
    assert_equal :different,classify("tax: 1","total(tax: nil)")
    assert_equal :unknown,classify("price","total(cart.price)")
    assert_equal :one_tag,classify("price","total(1)","total(2)")
    assert_equal :no_match,classify("price","total")
    assert_equal :no_default,classify("*args","total")
  end
end
