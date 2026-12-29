# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_checks"

class EntryChecksTest < Minitest::Test
  def first(text)
    node = Prism.parse("def f(x); #{text}; end").value.statements.body.first
    Chain::EntryChecks.first_guard(node.body.body.first)
  end

  def test_branch_is_not_rejection
    assert_equal :x,first("raise unless Shop === x")
    assert_equal :x,first("x.is_a?(Shop) || fail")
    assert_equal :x,first("raise if !x.kind_of?(Shop)")
    assert_nil first("return unless Shop === x")
    assert_nil first("raise unless x&.is_a?(Shop)")
    assert_nil first("use(x); raise unless Shop === x")
  end
end
