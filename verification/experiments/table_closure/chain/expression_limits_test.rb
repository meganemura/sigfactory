# frozen_string_literal: true

require "minitest/autorun"
require_relative "expression_limits"
require_relative "value_limits"
require_relative "container_limits"

class ExpressionLimitsTest < Minitest::Test
  def classify(klass, body)
    scan = klass.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; #{body}; end").value)
    scan.build
    scan.classify(scan.graph).values
  end

  def test_innermost_shape
    body = "def sell; if flag; [1]; else; [2]; end; end"
    assert_equal [:array_node], classify(Chain::ExpressionLimits, body)
    body = "def sell; if flag; [1]; else; fetch; end; end"
    assert_equal [:mixed_send], classify(Chain::ExpressionLimits, body)
  end

  def test_unknown_argument
    body = "def sell(price: 1); price; end; def run; sell(price: fetch); end"
    assert_equal [:call_node], classify(Chain::ValueLimits, body)
  end

  def test_nested_container_leaves
    tree = Prism.parse("{ a: [1, @price], b: [], **opts }").value
    assert_equal %i[literal literal read literal empty splat],
      Chain::ContainerLimits.leaves(tree.statements.body.first)
  end
end
