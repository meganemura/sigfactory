# frozen_string_literal: true

# Lean holds what the conformance saw to its model of Zip::File.open. Each
# change below takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zip_files"

class ZipFilesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def certify(changed = {})
    certified("zip_files", report: { "observations" => { "ends" => Contracts::ZipFiles::SEEN.merge(changed) } }, signatures: "")
  end

  def test_lean_holds_each_answer_and_each_change_is_refused
    assert_certificate(
      "a call with no block that gave no archive" => [{ "read" => "other" }],
      "a missing archive that opened" => [{ "missing" => "archive" }],
      "a block whose value was dropped" => [{ "block" => "archive" }]
    ) { |changed = {}| certify(changed) }
  end
end
