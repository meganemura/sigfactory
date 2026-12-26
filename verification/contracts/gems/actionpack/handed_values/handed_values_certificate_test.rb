# frozen_string_literal: true

# Lean holds which calls came back in the conformance to the rows. Each
# change below turns one answer round, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "handed_values"

class HandedValuesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::HandedValues

  def certify(**changed)
    certified("handed_values", report: { "observations" => CONTRACT::SEEN.merge(changed.transform_keys(&:to_s)) }, signatures: "")
  end

  def test_lean_holds_the_calls_to_the_rows_and_each_change_is_refused
    assert_certificate(
      "a value with no empty? that came back" => { "sanitize plain": true },
      "a message with no length that was verified" => { "verify no_length": true },
      "nil that was found by its signed id" => { "find_signed nil": true },
      "false that had a dom id" => { "dom_id false": true },
      "an object with no to_param that a route took" => { "route no_to_param": true },
      "an object that no anchor took" => { "anchor plain": false },
      "an object that no file field took" => { "file_field plain": false }
    ) { |**changed| certify(**changed) }
  end

  def test_a_call_the_conformance_did_not_make_stops_the_certificate
    assert_raises(KeyError) do
      certified("handed_values", report: { "observations" => CONTRACT::SEEN.except("route plain") }, signatures: "")
    end
  end
end
