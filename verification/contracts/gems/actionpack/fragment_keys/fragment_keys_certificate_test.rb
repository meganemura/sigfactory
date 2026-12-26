# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the full key of a fragment.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "fragment_keys"

class FragmentKeysCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::FragmentKeys::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a key that is no Array" => { classes: %w[Array NilClass Array Array] },
      "a nil key that adds a part" => { sizes: [3, 4, 3, 3] }
    ) { |**changed| certified("fragment_keys", report: report(**changed), signatures: "") }
  end
end
