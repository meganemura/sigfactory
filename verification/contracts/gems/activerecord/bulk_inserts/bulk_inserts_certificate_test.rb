# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "bulk_inserts"

class BulkInsertsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::BulkInserts::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a row of insert_all that was there" => ["insert_all", { "one is there" => [[2, 3], [[1, 9], [2, 9], [3, 6]]] }],
      "a row that insert_all wrote over" => ["insert_all", { "one is there" => [[3], [[1, 9], [2, 5], [3, 6]]] }],
      "a count" => ["upsert_all", { "new" => ["Integer", [[1, 9], [2, 9], [3, 5], [4, 6]]] }],
      "a row of upsert_all left out" => ["upsert_all", { "both are there" => [[], [[1, 5], [2, 6]]] }],
      "a result for a name that is no column" => ["insert_all", { "no such column" => [[3], [[1, 9], [2, 9]]] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("bulk_inserts", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("insert_all")].each do |results|
      assert_raises(KeyError) { certified("bulk_inserts", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
