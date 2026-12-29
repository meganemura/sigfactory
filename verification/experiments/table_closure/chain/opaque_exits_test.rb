# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_exits"

class OpaqueExitsTest < Minitest::Test
  def classify(body)
    parsed = Prism.parse("def choose(flag); #{body}; end")
    assert parsed.success?
    Chain::OpaqueExits.new.classify(parsed.value.statements.body)
  end

  def test_includes_discarded_return_and_implicit_nil
    assert_equal :calls,classify("return fetch if flag; 1")
    assert_equal :literal,classify("case flag; when true; 1; end")
    assert_equal :mixed,classify("flag && fetch")
    assert_equal :reads,classify("return flag unless ready; nil")
  end

  def test_rejects_incomplete_paths
    assert_equal :hidden_return,classify("items.each { return 1 }; 2")
    assert_equal :control,classify("begin; 1; ensure; return 2; end")
    assert_equal :compound_return,classify("return 1, 2")
  end
end
