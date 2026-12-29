# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_gate"

class FieldGateTest < Minitest::Test
  def classify(body, frame: false)
    scan = Chain::FieldGate.new
    tree = Prism.parse("class Shop; def buy; #{body}; end; end")
    assert tree.success?
    scan.scan(tree.value)
    scan.build
    scan.collect(frame: frame, nil_methods: Set["nil?"]).map(&:last)
  end

  def test_dominating_check_and_mutation
    assert_equal [:truth], classify("return unless @item; sell(@item)")
    assert_equal [:predicate], classify("sell(@item) unless @item.nil?")
    assert_equal [:unknown], classify("if @item; change; sell(@item); end")
    assert_equal [:unknown], classify("if @item; sell(change, @item); end")
    assert_equal [:unknown], classify("if @item; @item = nil; sell(@item); end", frame: true)
  end

  def test_prior_send_requires_frame_and_nil_exclusion
    assert_equal [:unknown], classify("@item.price; sell(@item)")
    assert_equal [:prior_send], classify("@item.price; sell(@item)", frame: true)
    assert_equal [:unknown], classify("@item.nil?; sell(@item)", frame: true)
    assert_equal [:unknown], classify("@item&.price; sell(@item)", frame: true)
    assert_equal [:unknown], classify("@item.price(@item = nil); sell(@item)", frame: true)
  end
end
