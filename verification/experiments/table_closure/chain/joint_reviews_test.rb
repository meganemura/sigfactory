# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_reviews"

class JointReviewsTest < Minitest::Test
  def trial(expr,mutate:false)
    tree = Prism.parse("class Shop; def run(a); #{expr}; end; def buy(x); x; end; end")
    assert tree.success?
    src = Chain::Source.new
    src.scan(tree.value)
    g = src.build
    inv = g.rows.keys.to_h { |k| [k,[:untyped,nil]] }
    model = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    formal = "p:::Shop#buy(x)"
    model.graph.rows[formal].reverse! if mutate
    scan = Chain::JointReviews.new
    scan.scan(tree.value)
    [scan.apply(model),scan.audit]
  end

  def test_same_occurrence
    model,audit = trial("buy(a)")
    id = "m:::Shop#run"
    old,fee = audit.fetch(id)
    source = "p:::Shop#run(a)"
    proof = model.replay([fee,source]).fetch(id)
    assert_equal Set[[:decision,source]],proof.types
    assert_includes proof.assumptions,:all_calls
    assert_includes proof.assumptions,:joint_review
    assert_nil model.replay([old,source])[id]
    assert_nil model.replay([fee])[id]
    assert_empty trial("buy(a); 2").last
    assert_empty trial("buy(a) { break 2 }").last
    assert_empty trial("buy(buy(a))").last
  end

  def test_separate_occurrences
    model,audit = trial("buy(1); buy(a)")
    id = "m:::Shop#run"
    _,fee = audit.fetch(id)
    other = model.graph.rows.fetch("p:::Shop#buy(x)").select { |e| e.kind==:gate }.map(&:source)-[fee]
    assert_equal 1,other.size
    assert_nil model.replay([fee,"p:::Shop#run(a)"])[id]
    assert_nil model.replay(other+["m:::Shop#buy"])[id]
    assert_empty trial("buy(1); buy(a)",mutate:true).last
  end
end
