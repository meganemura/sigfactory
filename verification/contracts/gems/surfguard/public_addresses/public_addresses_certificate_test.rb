# frozen_string_literal: true

# Lean holds what the conformance saw: Strings alone in a list, and true
# or false for an answer. Each change below takes one answer away, and
# Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "public_addresses"

class PublicAddressesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::PublicAddresses::SEEN

  def certify(seen: SEEN)
    certified("public_addresses", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "an address in place of its text" => { seen: SEEN.merge("lists" => SEEN["lists"].merge("public" => ["IPAddr"])) },
      "no list of two" => { seen: SEEN.merge("lists" => SEEN["lists"].except("both families")) },
      "a refusal that is nil" => { seen: SEEN.merge("refusals" => SEEN["refusals"].merge("private" => "nil")) }
    ) { |**changed| certify(**changed) }
  end
end
