# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the HTML helpers:
# each call gives a buffer, and tag with no name gives the builder. Each
# change below takes one of those away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "html_results"

class HtmlResultsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    seen = Contracts::HtmlResults::SEEN.transform_values(&:dup).merge(changed.transform_keys(&:to_s))
    { "observations" => seen }
  end

  def test_lean_holds_the_helpers_to_what_the_conformance_saw_and_each_change_is_refused
    assert_certificate(
      "a link that gives a plain String" => { link_to: %w[buffer String] },
      "a form that gives nil" => { form_with: %w[buffer buffer NilClass] },
      "a tag with a name that gives the builder" => { tag: %w[builder buffer builder] },
      "a tag with no name that gives a buffer" => { tag: %w[buffer buffer buffer] }
    ) { |**changed| certified("html_results", report: report(**changed), signatures: "") }
  end

  def test_a_row_the_conformance_did_not_hand_over_stops_the_writer
    seen = report["observations"].except("button_to")
    assert_raises(KeyError) { certified("html_results", report: { "observations" => seen }, signatures: "") }
  end
end
