# frozen_string_literal: true

# Lean holds what each block got to the model. Each change below breaks one
# row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "builder_blocks"

class BuilderBlocksCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CALLS = Contracts::BuilderBlocks::CALLS

  def report(**changed)
    { "observations" => { "blocks" => { "Jbuilder" => CALLS, "JbuilderTemplate" => CALLS.merge(changed.transform_keys(&:to_s)) } } }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a key that hands its block an element" => { "key" => %w[element] },
      "a list that hands on the builder" => { "key of a list" => %w[builder] },
      "a list that hands on one element of two" => { "array!" => %w[element] },
      "a Hash that hands on another value" => { "key of a Hash" => %w[other] },
      "nil that hands on something" => { "key of nil" => %w[nil] }
    ) { |**changed| certified("builder_blocks", report: report(**changed), signatures: "") }
  end
end
