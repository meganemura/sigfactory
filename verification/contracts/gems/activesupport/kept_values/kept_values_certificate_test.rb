# frozen_string_literal: true

# Lean holds what presence, presence_in, and in? gave, and the written
# returns, to the model of their bodies. Each change below takes one
# answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "kept_values"

class KeptValuesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SIGNATURES = "class Object\n  def presence: () -> self?\n  def presence_in: (untyped) -> self?\nend\n"
  SEEN = Contracts::KeptValues::SEEN

  def certify(seen: {}, signatures: SIGNATURES)
    certified("kept_values", report: { "observations" => SEEN.merge(seen) }, signatures:)
  end

  def test_lean_holds_the_calls_and_the_returns_and_each_change_is_refused
    assert_certificate(
      "another object" => { seen: { "kept" => SEEN["kept"].merge("text" => "another") } },
      "in? that takes all" => { seen: { "inside" => SEEN["inside"].merge("Set" => [true, true]) } },
      "a kind missing" => { seen: { "inside" => SEEN["inside"].except("Range") } },
      "a return with no nil" => { signatures: SIGNATURES.sub("presence: () -> self?", "presence: () -> self") }
    ) { |**changed| certify(**changed) }
  end
end
