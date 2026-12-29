# frozen_string_literal: true

require "minitest/autorun"
require_relative "keyword_views"

class KeywordViewsTest < Minitest::Test
  def test_narrow_change
    text = "module ::Shop\n  def show: (::String item, **untyped values) -> ::String\nend\n"
    proposal = KeywordViews.members(text, "::Shop", "show", "?mode: ::Symbol, ?data: { text: ::String }")
    assert_includes proposal, "?mode: ::Symbol"
    assert_raises(RuntimeError) { KeywordViews.members(proposal, "::Shop", "show", "**::Symbol") }
  end

  def test_one_message
    source = 'show("item", mode: :small)'
    copy, line, col = KeywordViews.change(source, 1, 0, "show", "mode")
    assert_equal source.bytesize, copy.bytesize
    assert_equal [1, source.index(":small")], [line, col]
    assert_equal 'show("item", mode: 1     )', copy
    assert_nil KeywordViews.change(source, 1, 0, "show", "data")
    assert_raises(RuntimeError) { KeywordViews.change("show(**data)", 1, 0, "show", "mode") }
  end
end
