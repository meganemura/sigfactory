# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_cross"

class QueryCrossTest < Minitest::Test
  def test_all_sources_required
    labels = { a: [:first, "::Shop | nil"], b: [:find, "::Shop | nil"], c: [:find, "::Item | nil"] }
    check = ->(*sources) { Chain::QueryCross.compare_sources("Shop", sources, labels) }
    assert_equal :covered, check.call(:a, :b)
    assert_equal :partial, check.call(:a, :unknown)
    assert_equal :conflict, check.call(:a, :c, :unknown)
    assert_equal :unresolved, check.call(:unknown)
    assert_equal :no_writer, check.call
  end
end
