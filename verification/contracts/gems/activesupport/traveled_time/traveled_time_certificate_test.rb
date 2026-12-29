# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "traveled_time"

class TraveledTimeCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::TraveledTime::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a clock that stays behind a block" => ["real", { "travel_to with a block" => [5, 5, "the block's value"] }],
      "nil for a block" => ["real", { "travel with a block" => [2, "real", "nil"] }],
      "travel that starts at the real time" => ["moved", { "travel with a block" => [2, 3, "the block's value"] }],
      "a block inside a block" => ["in a block", { "travel_to with a block" => [5, 3, "the block's value"] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("traveled_time", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("moved")].each do |results|
      assert_raises(KeyError) { certified("traveled_time", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
