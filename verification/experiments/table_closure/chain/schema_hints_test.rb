# frozen_string_literal: true

require "minitest/autorun"
require_relative "schema_hints"

class SchemaHintsTest < Minitest::Test
  def test_literal_columns_and_attribute_types_only
    index = Chain::SchemaHints.new
    index.read(Prism.parse('t.integer "price"; t.index "name"; t.string dynamic').value,db:true)
    index.read(Prism.parse('attribute :price, :decimal; attribute :name, dynamic').value,db:false)
    assert_equal({"price"=>Set["integer"]},index.columns)
    assert_equal({"price"=>Set["decimal"]},index.casts)
    assert_equal "price",Chain::SchemaHints.label("p:::Shop#sell(price)")
  end
end
