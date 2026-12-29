# frozen_string_literal: true

# Lean holds what each call gave to its model of the four bodies. Each
# change below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "text_results"

class TextResultsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::TextResults::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a text of truncate for nil" => ["truncate", { "nil" => "safe" }],
      "a text of truncate that nobody marked as safe" => ["truncate", { "not escaped" => "plain" }],
      "nil from simple_format" => ["simple_format", { "nil" => "nothing" }],
      "a safe text of pluralize" => ["pluralize", { "safe word" => "safe" }],
      "another value of time_ago_in_words" => ["time_ago_in_words", { "missing" => "Hash" }]
    ) do |method = nil, rows = nil|
      results = method ? RESULTS.merge(method => RESULTS.fetch(method).merge(rows)) : RESULTS
      certified("text_results", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # A helper that the report does not hold is not certified in silence.
  def test_a_report_without_a_helper_is_refused
    [{}, RESULTS.except("truncate")].each do |results|
      assert_raises(KeyError) { certified("text_results", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
