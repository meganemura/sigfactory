# frozen_string_literal: true

require "minitest/autorun"
require_relative "outcome_checks"

class OutcomeLimitsTest < Minitest::Test
  def classify(body)
    method = Prism.parse("def sell(x); #{body}; end").value.statements.body.first
    Chain::OutcomeLimits.classify(method)
  end

  def test_all_syntactic_exits
    assert_equal :literal, classify("case x; when 1; :a; else; :b; end")
    assert_equal :comparison, classify("return false if x; x == 1")
    assert_nil classify("return x if flag; true")
    assert_nil classify("x&.valid?")
    assert_nil classify("x && x.valid?")
    assert_nil classify("1 rescue x")
  end

  def test_checked_proof_alongside_existing_input
    g = Chain::Graph.new
    g.add("a",:result,stop: :outside)
    g.add("b",:read,source: "a")
    g.add("c",:read,source: "b")
    data = [[g,%w[a b c],Set.new,Set.new,[],{}]]
    copy, _, _, fees = Chain::OutcomeChecks.gate(data,[{"b" => :predicate}],[:predicate]).first
    model = Chain::Minimum.new(copy)
    assert_equal Set["b","c"], model.close(fees) - fees
    assert_equal Set["a","b","c"], model.close(["a"]) - fees
    assert_empty model.close([])
  end
end
