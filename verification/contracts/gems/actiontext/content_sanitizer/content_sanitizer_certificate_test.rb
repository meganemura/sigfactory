# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the
# content_sanitizer contract. Each change below breaks one row, and Lean
# refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "content_sanitizer"

class ContentSanitizerCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ContentSanitizer::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a sanitizer of another class" => { classes: ["Rails::HTML4::SafeListSanitizer", "Rails::HTML4::SafeListSanitizer", "Rails::HTML5::FullSanitizer"] },
      "a write that changed nothing" => { classes: ["Rails::HTML4::SafeListSanitizer"] * 3 },
      "a read that was not made" => { classes: Contracts::ContentSanitizer::CLASSES }
    ) { |**changed| certified("content_sanitizer", report: report(**changed), signatures: "") }
  end
end
