# frozen_string_literal: true

# Lean holds what the conformance saw to the model of what the two helpers give.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "captured_html"

class CapturedHtmlCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::CapturedHtml::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a block that ends with a number gives it" => { captured: %w[buffer buffer buffer buffer buffer nil Integer nil] },
      "a block that writes gives nil" => { captured: %w[nil buffer buffer buffer buffer nil nil nil] },
      "a text that is not made safe" => { sanitized: %w[buffer buffer String nil] }
    ) { |**changed| certified("captured_html", report: report(**changed), signatures: "") }
  end
end
