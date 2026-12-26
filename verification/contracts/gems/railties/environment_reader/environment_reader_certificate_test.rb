# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the
# environment_reader contract. Each change below breaks one row, and Lean
# refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "environment_reader"

class EnvironmentReaderCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::EnvironmentReader::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "an environment of another class after a write" => { classes: ["ActiveSupport::EnvironmentInquirer", "String"] },
      "a development that is not local" => { asked: [true, false, false, false] },
      "a default environment that answers for another" => { written: [false, false, true, false] },
      "a question that every name answers" => { own: [true, true] }
    ) { |**changed| certified("environment_reader", report: report(**changed), signatures: "") }
  end
end
