# frozen_string_literal: true

# Lean holds what the conformance saw to its model of match?. Each change
# below takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "platform_matches"

class PlatformMatchesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::PlatformMatches::SEEN

  def certify(seen: SEEN)
    certified("platform_matches", report: { "observations" => { "matches" => seen } }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "nil with no user agent" => { seen: SEEN.merge("none" => "nil") },
      "a phone that did not match" => { seen: SEEN.merge("phone" => "false") },
      "no desktop seen" => { seen: SEEN.except("desktop") }
    ) { |**changed| certify(**changed) }
  end
end
