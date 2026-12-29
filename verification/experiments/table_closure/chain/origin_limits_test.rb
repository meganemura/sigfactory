# frozen_string_literal: true

require "minitest/autorun"
require_relative "gem_evidence"

class OriginLimitsTest < Minitest::Test
  def test_requires_matching_name
    token = 'external:[["::Shop",false,"price"],null]'
    path = "/runbox/gems/sample/lib/active_model/attribute_methods.rb"
    info = [path, 1, "price"]
    modules = { "Shop" => { "methods" => { "price" => info } } }
    assert_equal :attributes, Chain::OriginLimits.kind(token, modules)
    info[2] = "other"
    assert_equal :unresolved, Chain::OriginLimits.kind(token, modules)
  end

  def test_grant_preserves_check
    g = Chain::Graph.new
    g.add("m",:read,source: "a")
    g.add("m",:gate,source: "fee")
    g.add("a",:contract,stop: :outside)
    g.add("fee",:review,stop: :outside)
    copy,_,extra,fees = Chain::OriginLimits.grant([[g,["m"],Set["a"],Set["fee"],[],{}]], [{"a" => :query}], [:query]).first
    assert_empty extra
    assert_equal Set["fee"],fees
    assert_equal Set["a"],Chain::Minimum.new(copy).close([])
    assert_equal :outside,g.rows["a"].first.stop
  end

  def test_explicit_exit_is_not_tail_only
    body = Prism.parse("def sell; return 2 if flag; self; end").value.statements.body.first
    assert_equal :explicit, Chain::GemEvidence.shape(body)
  end
end
