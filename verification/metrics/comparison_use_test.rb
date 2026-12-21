# frozen_string_literal: true

require "minitest/autorun"
require_relative "comparison_use"

class ComparisonUseTest < Minitest::Test
  def test_operator_sides
    lines = []
    src = <<~RUBY
      (x&.y == "a") || tail
      (x&.y == "a") && tail
      before || (x&.y == "a")
      if before && (x&.y == check)
        work
      end
    RUBY
    assert_equal({"string_node/masked" => 1, "string_node/value" => 2, "call_node/test" => 1},
                 ComparisonUse.count([src], lines))
    assert_equal 3, lines.size
  end

  def test_branch_and_return
    old = nil == "a"
    edited = nil&.==("a")
    assert_equal false, old
    assert_nil edited
    assert_equal (old ? 1 : 2), (edited ? 1 : 2)
    assert_equal (old || 3), (edited || 3)
    refute_equal (old && 3), (edited && 3)
  end

  def test_effectful_operand
    seen = []
    operand = -> { seen << :read; "a" }
    old = (nil == operand.call) || 3
    assert_equal [:read], seen
    seen.clear
    assert_equal old, nil&.==(operand.call) || 3
    assert_empty seen
  end
end
