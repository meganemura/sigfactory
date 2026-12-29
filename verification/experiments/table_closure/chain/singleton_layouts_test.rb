# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_layouts"

class SingletonLayoutsTest < Minitest::Test
  def test_repeated_calls_keep_both_layouts
    node = Prism.parse("def use(x); x.sell; x.sell(1); x&.skip; list.each { |x| x.other }; end").value.statements.body.first
    calls = Chain::SingletonLayouts.calls(node,node.parameters.requireds.first)
    assert_equal [:sell,:sell],calls.map(&:name)
    assert_equal [0,1],calls.map { |call| Chain::CallShapes.arity(call) }.sort
  end
end
