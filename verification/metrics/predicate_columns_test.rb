# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_columns"

class PredicateColumnsTest < Minitest::Test
  def test_matching
    sources = ["class Item; def check; return if ok?; end; def ok? = flag? && other?; end"]
    schema = 'create_table "items" do |t|; t.boolean "flag"; t.string "other"; end'
    assert_equal({boolean_candidate: 1, other: 1}, PredicateColumns.count(sources, schema))
    assert_equal({unknown_table: 2}, PredicateColumns.count(sources, [schema, schema].join("\n")))
    assert_raises(RuntimeError) { PredicateColumns.count(sources, "def") }
  end
end
