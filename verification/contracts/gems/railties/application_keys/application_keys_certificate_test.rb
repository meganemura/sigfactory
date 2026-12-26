# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the application_keys
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "application_keys"

class ApplicationKeysCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ApplicationKeys::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a key that is no String" => { key: ["Integer", true] },
      "a verifier of another class" => { verifier: ["Integer", true] },
      "a generator made again for a second read" => { generator: [Contracts::ApplicationKeys::CACHING, false] },
      "a written table that gives a verifier" => { written: [Contracts::ApplicationKeys::VERIFIER, true] }
    ) { |**changed| certified("application_keys", report: report(**changed), signatures: "") }
  end
end
