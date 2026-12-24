# frozen_string_literal: true

# Lean holds the classes each way into a request brought to the ones the
# model gives. Each change below makes one way bring another class, and
# Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_values"

class RequestValuesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def certify(**changed)
    seen = Contracts::RequestValues::SEEN.merge(changed.transform_keys(&:to_s))
    certified("request_values", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_the_classes_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a date in a JSON body" => { json: %w[Date String] },
      "an integer in a query" => { query: %w[Integer String] },
      "a segment of the path that is nil" => { path: %w[NilClass String] }
    ) { |**changed| certify(**changed) }
  end
end
