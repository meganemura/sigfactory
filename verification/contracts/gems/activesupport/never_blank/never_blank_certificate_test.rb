# frozen_string_literal: true

# Lean holds what blank? and present? gave on the five owners, and the
# written returns, to the ten literal bodies. Each change below takes one
# answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "never_blank"

class NeverBlankCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SIGNATURES = Contracts::NeverBlank::FILES.keys.map { "class #{_1}\n  def blank?: () -> false\n  def present?: () -> true\nend\n" }.join
  GAVE = Contracts::NeverBlank::GAVE

  def certify(gave: GAVE, signatures: SIGNATURES)
    certified("never_blank", report: { "observations" => { "gave" => gave } }, signatures:)
  end

  def test_lean_holds_the_calls_and_the_returns_and_each_change_is_refused
    assert_certificate(
      "a blank number" => { gave: GAVE.merge("Numeric" => [true, true]) },
      "an absent date" => { gave: GAVE.merge("Date" => [false, false]) },
      "an owner missing" => { gave: GAVE.except("ActiveSupport::TimeWithZone") },
      "a written bool" => { signatures: SIGNATURES.sub("def present?: () -> true", "def present?: () -> bool") },
      "a return written twice" => { signatures: SIGNATURES + "class Time\n  def blank?: () -> false\nend\n" }
    ) { |**changed| certify(**changed) }
  end
end
