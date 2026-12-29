# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "custom_validations"

class CustomValidationsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::CustomValidations::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a block on another object" => ["self", { "block" => "Class" }],
      "a false value that makes a record invalid" => ["valid", { "one that gives false" => [[[true, false, false, false]], false, 1] }],
      "an error that leaves a record valid" => ["valid", { "one that adds" => [[[true, true, false, true]], true, 1] }],
      "a check behind an abort" => ["valid", { "abort, then one that adds" => [[[true, false, true, false], [true, true, false, true]], false, 2] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("custom_validations", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end
end
