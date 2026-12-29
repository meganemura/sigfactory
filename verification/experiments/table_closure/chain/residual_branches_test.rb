# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_branches"

class ResidualBranchesTest < Minitest::Test
  def test_nested_arms
    node = Prism.parse("if ready; price; elsif later; 1; end").value
    assert_equal [:call_node,:integer_node,nil],Chain::ResidualBranches.leaves(node.statements).map { |n| n&.type }
  end
end
