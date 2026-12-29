# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "column_aggregates"

class ColumnAggregatesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::ColumnAggregates::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "nil for a sum of no rows" => ["sum", { "decimal" => ["whole", "nothing", "big", "big"] }],
      "a decimal zero of none" => ["sum", { "decimal" => ["big", "big", "big", "big"] }],
      "a decimal for a column with no scale" => ["maximum", { "units" => ["nothing", "nothing", "nothing", "big"] }],
      "a whole number for an average" => ["average", { "integer" => ["nothing", "nothing", "nothing", "whole"] }],
      "a number for a minimum of no rows" => ["minimum", { "integer" => ["nothing", "whole", "nothing", "whole"] }],
      "the name of an enum's value" => ["maximum", { "enum" => ["nothing", "nothing", "nothing", "text"] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("column_aggregates", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("average")].each do |results|
      assert_raises(KeyError) { certified("column_aggregates", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
