# frozen_string_literal: true

# Lean holds the classes each method got to the ones the model gives for
# the type. Each change below makes one method get another class, or a nil
# that it must not, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "graphql_arguments"

class GraphqlArgumentsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::GraphqlArguments::SEEN

  def certify(key: "required", **changed)
    certified("graphql_arguments", report: { "observations" => SEEN.merge(key => SEEN.fetch(key).merge(changed.transform_keys(&:to_s))) }, signatures: "")
  end

  def test_lean_holds_the_classes_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a required integer that was nil" => { Int: %w[Integer NilClass] },
      "a float that was an Integer" => { Float: %w[Float Integer] },
      "an optional date that was never nil" => { key: "optional", ISO8601Date: %w[Date] }
    ) { |**changed| certify(**changed) }
  end
end
