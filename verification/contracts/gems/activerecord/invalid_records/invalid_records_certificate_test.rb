# frozen_string_literal: true

# Lean holds each error the conformance rescued to its model, and refuses
# one that held another object or no record.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "invalid_records"

class InvalidRecordsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  RAISED = Contracts::InvalidRecords::SEEN.fetch(:raised)

  def certify(raised) = certified("invalid_records", report: { "observations" => { "raised" => raised } }, signatures: "")

  def test_lean_holds_each_error_to_the_model
    assert_equal [true, ""], certify(RAISED)
  end

  def test_each_other_error_is_refused
    { "save!" => [false, true], "autosaved" => [true, false], "create_association!" => [false, false] }.each do |name, row|
      taken, printed = certify(RAISED.merge(name => row))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
