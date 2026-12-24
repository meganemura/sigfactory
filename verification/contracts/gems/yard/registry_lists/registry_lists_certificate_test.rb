# frozen_string_literal: true

# Lean holds what the conformance saw to its model of the registry. Each
# change below takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "registry_lists"

class RegistryListsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::RegistryLists::SEEN

  def certify(seen: SEEN)
    certified("registry_lists", report: { "observations" => { "lists" => seen } }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "an answer that is no Array" => { seen: SEEN.merge("no type" => ["Hash", 2]) },
      "an object of another type" => { seen: SEEN.merge("one type" => ["Array", 2]) },
      "no answer for two types" => { seen: SEEN.except("two types") }
    ) { |**changed| certify(**changed) }
  end
end
