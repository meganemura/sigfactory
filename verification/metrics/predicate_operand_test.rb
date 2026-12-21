# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_operand"

class PredicateOperandTest < Minitest::Test
  def test_leaf_order
    root = Prism.parse("(@x && !check) || (foo.bar && obj&.ready? && test(1) && list.any? { true })").value.statements.body.first
    kinds = []
    PredicateTree.lower(root, []) { |leaf| kinds << PredicateOperand.kind(leaf) }
    assert_equal %i[field negation explicit safe_navigation arguments block], kinds
  end

  def test_dispatch
    override = Class.new do
      def ! = true
    end.new
    assert_equal true, !override
    assert_equal true, (override ? true : false)

    lines = ["import PredicateOperand", "open Sigfactory.PredicateOperand"]
    {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}.each do |v, term|
      lines << "#guard branch (.builtinNot (.field #{term})) == some #{!v}"
    end
    lines << "#guard branch (.builtinNot .unknown) == none"
    lines << "#guard branch (.send (fun _ => .terminal 0) (fun _ => .nil_) [.blocked]) == none"
    lines << "#guard branch (.builtinNot (.send (fun _ => .terminal 0) (fun _ => .nil_) [.miss, .body 1])) == some true"
    SelectorReplay.verify(lines)
  end
end
