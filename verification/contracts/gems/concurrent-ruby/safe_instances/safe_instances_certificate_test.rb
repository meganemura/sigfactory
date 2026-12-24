# frozen_string_literal: true

# Lean holds what the conformance saw to its model of new. Each change
# below takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "safe_instances"

class SafeInstancesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::SafeInstances::SEEN

  def certify(seen: SEEN)
    certified("safe_instances", report: { "observations" => { "instances" => seen } }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "an object of another class" => { seen: SEEN.merge("parent" => false) },
      "no child seen" => { seen: SEEN.except("child") },
      "initialize's value given back" => { seen: SEEN.merge("other_end" => false) }
    ) { |**changed| certify(**changed) }
  end
end
