# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "performed_jobs"

class PerformedJobsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::PerformedJobs::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "nil for a job that was halted" => ["perform_now", { "halted" => "nil" }],
      "the value of a handler" => ["perform_now", { "error for rescue_from" => "value" }],
      "an error that no handler took" => ["perform_now", { "error with no handler" => "error" }],
      "a queue without its prefix" => ["queue", { "a symbol" => ["mail", "mail"] }],
      "another queue for no name" => ["queue", { "nothing" => ["mail", "app_default"] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("performed_jobs", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("queue")].each do |results|
      assert_raises(KeyError) { certified("performed_jobs", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
