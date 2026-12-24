# frozen_string_literal: true

# Lean takes a run in which each call gave a Hash, and refuses one that
# gave another value.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "serialized_hashes"

class SerializedHashesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "gave" => Contracts::SerializedHashes::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_a_hash_and_refuses_another_value
    assert_certificate("an as_json that gave a list" => { json: "Array" }) do |**changed|
      certified("serialized_hashes", report: report(**changed), signatures: "")
    end
  end
end
