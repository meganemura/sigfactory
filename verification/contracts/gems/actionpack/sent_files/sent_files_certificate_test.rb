# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the sent_files
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "sent_files"

class SentFilesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::SentFiles::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a send_file that gives the status" => { plain: ["Integer", true] },
      "a body that the response does not stream" => { typed: [Contracts::SentFiles::BODY, false] },
      "a missing file that gives a body" => { missing: [Contracts::SentFiles::BODY, true] }
    ) { |**changed| certified("sent_files", report: report(**changed), signatures: "") }
  end
end
