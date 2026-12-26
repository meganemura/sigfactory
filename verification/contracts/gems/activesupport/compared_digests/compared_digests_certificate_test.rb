# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the two comparisons.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "compared_digests"

class ComparedDigestsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ComparedDigests::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "two texts that differ are equal" => { compared: %w[true true false true] },
      "two lengths raise" => { compared: %w[true false raised true] },
      "a fixed comparison of two lengths gives false" => { fixed: %w[true false false true] }
    ) { |**changed| certified("compared_digests", report: report(**changed), signatures: "") }
  end
end
