# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the controller_helpers
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "controller_helpers"

class ControllerHelpersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ControllerHelpers::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "an object whose helpers is no view" => { object: %w[String own] },
      "a class whose view answers with another helper" => { class: %w[ActionView::Base other] },
      "a class below that answers with the helper above" => { below: %w[ActionView::Base own] },
      "a view made again for a second read" => { kept: false }
    ) { |**changed| certified("controller_helpers", report: report(**changed), signatures: "") }
  end
end
