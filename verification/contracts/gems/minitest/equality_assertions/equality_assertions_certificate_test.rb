# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "equality_assertions"

class EqualityAssertionsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def test_rejects_a_different_return_or_a_failure_that_passed
    assert_certificate("different result" => { equal: "other" }, "comparison failed" => { different: "passed" }) do |**changed|
      ends = Contracts::EqualityAssertions::SEEN.merge(changed.transform_keys(&:to_s))
      certified("equality_assertions", report: { "observations" => { "ends" => ends } }, signatures: "")
    end
  end
end
