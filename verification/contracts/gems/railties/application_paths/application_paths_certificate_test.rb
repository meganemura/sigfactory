# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the
# application_paths contract. Each change below breaks one row, and Lean
# refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "application_paths"

class ApplicationPathsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ApplicationPaths::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a root that Rails found and is no Pathname" => { found: "String" },
      "a root that a write left as it was given" => { written: %w[String Pathname] },
      "a write of nil that was kept" => { refused: false },
      "a public path that is no Pathname" => { public: %w[Pathname NilClass] },
      "a configuration made by hand that found a root" => { by_hand: "Pathname" }
    ) { |**changed| certified("application_paths", report: report(**changed), signatures: "") }
  end
end
