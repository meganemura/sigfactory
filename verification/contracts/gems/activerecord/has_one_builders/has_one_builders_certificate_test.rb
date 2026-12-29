# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "has_one_builders"

class HasOneBuildersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::HasOneBuilders::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "an attribute that only the owner has" => ["build", { "saved owner" => "built" }],
      "a record on an owner that is not saved" => ["create", { "new target" => "saved" }],
      "an unsaved record of create!" => ["create!", { "saved invalid" => "built" }],
      "an error of create for a record that is not valid" => ["create", { "saved invalid" => "invalid" }],
      "a record of another class" => ["build", { "saved both" => "String" }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("has_one_builders", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end

  # What the report does not hold is not certified in silence.
  def test_a_report_with_a_part_left_out_is_refused
    [{}, RESULTS.except("build")].each do |results|
      assert_raises(KeyError) { certified("has_one_builders", report: { "observations" => { "results" => results } }, signatures: "") }
    end
  end
end
