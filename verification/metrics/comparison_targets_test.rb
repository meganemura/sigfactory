# frozen_string_literal: true

require "minitest/autorun"
require_relative "comparison_targets"

class ComparisonTargetsTest < Minitest::Test
  def test_column_is_only_a_candidate
    sources = ["class Item; def check(x); x&.id == owner_id; end; end"]
    schema = 'create_table "items" do |t|; t.bigint "owner_id", null: false; end'
    assert_equal({"bigint/literal_not_null" => 1}, ComparisonTargets.count(sources, schema))
    assert_equal({"bigint/unspecified_or_nullable" => 1}, ComparisonTargets.count(sources, schema.sub("false", "true")))
    assert_equal({unknown_table: 1}, ComparisonTargets.count(sources, [schema, schema].join("\n")))
    assert_equal({named_definition: 1}, ComparisonTargets.count(sources + ["def owner_id = nil"], schema))
  end
end
