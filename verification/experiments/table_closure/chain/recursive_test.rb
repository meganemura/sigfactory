# frozen_string_literal: true

require "minitest/autorun"
require_relative "recursive"

class RecursiveTest < Minitest::Test
  ID = "m:::Shop#price"

  def build(body)
    scan = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; def price(flag); #{body}; end; end").value)
    scan.build
    [scan.graph, Chain::Recursive.reduce(scan.exits)]
  end

  def test_finite_forwarding
    old, current = build("return 1 if flag; price(flag)")
    assert_nil old.close[ID]
    answer = current.close.fetch(ID)
    assert_equal "::Integer", answer.type
    assert_includes answer.requires, :strict_subcall
    assert_empty answer.decisions
    assert_nil build("price(flag)").last.close[ID]
    assert_nil build("return 1 if flag; return false if other; price(flag)").last.close[ID]
    assert_nil build("return 1 if flag; price(flag) + 1").last.close[ID]
  end

  def test_do_not_hide_an_incompatible_new_answer
    old, current = build("return 1 if flag; price(flag)")
    report = Chain::Retain.new(old, current, {ID => [:typed, "::String"]}).measure
    refute report[:feasible]
    assert_equal 1, report[:unassisted][:conflict]
  end

  def test_keep_decision_if_new_input_is_missing
    old, current = build("return 1 if flag; flag")
    report = Chain::Retain.new(old, current, {ID => [:typed, "::Integer"]}).measure
    assert_equal 1, report[:kept]
    assert_equal({missing_input: 1}, report[:reasons])
  end
end
