# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the error_messages
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "error_messages"

class ErrorMessagesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ErrorMessages::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a dup whose messages are no Array" => { lists: %w[Array Array Integer] },
      "a message made a String" => { messages: %w[String String] },
      "a copy that kept the Array" => { copied: "Array" }
    ) { |**changed| certified("error_messages", report: report(**changed), signatures: "") }
  end
end
