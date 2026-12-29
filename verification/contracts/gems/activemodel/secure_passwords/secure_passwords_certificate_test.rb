# frozen_string_literal: true

# Lean holds what each call gave to its model of the bodies. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "secure_passwords"

class SecurePasswordsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RESULTS = Contracts::SecurePasswords::SEEN.fetch(:results)

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "an empty text that lets one in" => ["assigned", { "an empty text" => [["false", "false", "record"], false] }],
      "an empty text that takes the password away" => ["assigned", { "a password, then an empty text" => [["false", "false", "false"], false] }],
      "a record that is valid without a password" => ["assigned", { "nothing" => [["false", "false", "false"], true] }],
      "another confirmation that is taken" => ["assigned", { "one with another confirmation" => [["record", "false", "false"], true] }]
    ) do |group = nil, rows = nil|
      results = group ? RESULTS.merge(group => RESULTS.fetch(group).merge(rows)) : RESULTS
      certified("secure_passwords", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end
end
