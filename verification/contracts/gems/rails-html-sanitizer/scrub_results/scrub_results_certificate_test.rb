# frozen_string_literal: true

# Lean holds what the conformance saw to the model of what a scrubber gives.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "scrub_results"

class ScrubResultsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ScrubResults::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a dropped node that goes on" => { marks: %w[go go go go] },
      "a mark that is no plain Object" => { class: "Symbol" },
      "a question that gives nil" => { asked: %w[FalseClass TrueClass NilClass] }
    ) { |**changed| certified("scrub_results", report: report(**changed), signatures: "") }
  end
end
