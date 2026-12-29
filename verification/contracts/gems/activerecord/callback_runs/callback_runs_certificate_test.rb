# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "callback_runs"

class CallbackRunsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::CallbackRuns::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a block on another object" => ["self", { "before_save" => { "method" => "record", "block" => "Class", "block with a parameter" => "record" } }],
      "after_save ahead of after_create" => ["quiet", { "create" => [["before_validation", "before_save", "before_create", "after_save", "after_create", "after_create_commit"], true, "true"] }],
      "false that stops the write" => ["false", { "create" => {"before_save" => [["before_validation", "before_save"], false, "false"]} }],
      "an abort that leaves the row" => ["abort", { "create" => {"before_save" => [["before_validation", "before_save"], true, "false"]} }],
      "a _commit callback of another write" => ["quiet", { "destroy" => [["before_destroy", "after_destroy", "after_update_commit"], true, "record"] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows) { |_, was, now| was.is_a?(Hash) ? was.merge(now) : now }) : RESULTS
      certified("callback_runs", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("abort")].each do |results|
      assert_raises(KeyError) { certified("callback_runs", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
