# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "cache_calls"

class CacheCallsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::CacheCalls::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a kept nil that fetch does not see" => ["memory", { "a written nil" => ["true", "nil", "true", "two ran", "true"] }],
      "nil for exist?" => ["memory", { "nothing is there" => ["nil", "nil", "false"] }],
      "a null store that keeps" => ["null", { "a value" => ["true", "one", "false", "two ran", "nil", "false", "nil", "false"] }],
      "an entry that ran out and is read" => ["memory", { "an entry that ran out" => ["true", "", "false", "true", "true", "", "one", "false", "true", "", "two ran", "two", "", "true"] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("cache_calls", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("memory")].each do |results|
      assert_raises(KeyError) { certified("cache_calls", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
