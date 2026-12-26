# frozen_string_literal: true

# Lean holds what the conformance saw to the model of what the helpers give.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "turbo_elements"

class TurboElementsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::TurboElements::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a frame that is a plain text" => { frames: %w[buffer buffer String buffer] },
      "an action with no row" => { actions: %w[buffer buffer buffer] },
      "a refresh that gives nil" => { refresh: "NilClass" },
      "a source that is a plain text" => { source: "String" }
    ) { |**changed| certified("turbo_elements", report: report(**changed), signatures: "") }
  end
end
