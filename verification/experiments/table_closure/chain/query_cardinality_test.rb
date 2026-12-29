# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_cardinality"

class QueryCardinalityTest < Minitest::Test
  def test_shapes
    { "params[:id]" => :parameter, "params[:key] || params[:id]" => :parameter,
      "params[:key] || []" => :unknown, "[]" => :array, "[1]" => :array,
      "1" => :scalar, "1, 2" => :multiple_or_dynamic, "*ids" => :unknown,
      "other.params[:id]" => :unknown }.each do |args, expected|
      node = Prism.parse("Shop.find(#{args})").value.statements.body.first
      assert_equal expected, Chain::QueryCardinality.shape(node)
    end
  end
end
