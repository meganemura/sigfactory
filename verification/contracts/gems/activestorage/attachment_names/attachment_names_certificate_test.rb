# frozen_string_literal: true

# Lean holds the keys the conformance saw to the names its classes
# declared. Each change below adds a key no class declared, and Lean
# refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "attachment_names"

class AttachmentNamesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "keys" => Contracts::AttachmentNames::KEYS.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_holds_the_keys_to_the_declared_names_and_each_change_is_refused
    assert_certificate(
      "a key no class declared" => { crate: "label,photos,cover,avatar" },
      "a record with a key of its own" => { record: "label,stamp" }
    ) { |**changed| certified("attachment_names", report: report(**changed), signatures: "") }
  end

  def test_a_row_the_conformance_did_not_hand_over_stops_the_writer
    keys = Contracts::AttachmentNames::KEYS.except("record")
    assert_raises(KeyError) { certified("attachment_names", report: { "observations" => { "keys" => keys } }, signatures: "") }
  end
end
