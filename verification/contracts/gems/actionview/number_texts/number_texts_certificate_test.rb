# frozen_string_literal: true

# Lean holds what each call gave to its model of the helper. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "number_texts"

class NumberTextsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::NumberTexts::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "nil for a number" => { "integer" => "nothing" },
      "a text for nil" => { "nil" => "safe" },
      "a number that is not marked as safe" => { "decimal" => "unmarked" },
      "words that are marked as safe" => { "words" => "safe" },
      "a value of another class" => { "float" => "Integer" }
    ) do |**changed|
      results = RESULTS.merge("number_with_delimiter" => RESULTS.fetch("number_with_delimiter").merge(changed.transform_keys(&:to_s)))
      certified("number_texts", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # A helper that the report does not hold is not certified in silence.
  def test_a_report_without_a_helper_is_refused
    [{}, RESULTS.except("number_with_delimiter")].each do |results|
      assert_raises(KeyError) { certified("number_texts", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
