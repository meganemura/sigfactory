# frozen_string_literal: true

# Lean holds the answers of each step to the model of the defs that write
# a record's state, and the written returns to bool. Each change below
# takes one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_states"

class RecordStatesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RecordStates
  SIGNATURES = "module ActiveRecord\nend\n" + CONTRACT::OWNERS.group_by { _2 }.map { |owner, questions|
    "module #{owner}\n#{questions.map { |name, _| "  def #{name}: () -> bool\n" }.join}end\n"
  }.join

  def certify(signatures = SIGNATURES, **changed)
    steps = CONTRACT::SEEN.merge(changed.transform_keys { _1.to_s.tr("_", " ") }).compact
    certified("record_states", report: { "observations" => { "steps" => steps } }, signatures:)
  end

  def test_lean_holds_each_step_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a saved record that is new" => { saved: "tftfftf" },
      "a rollback that left the record saved" => { rolled_back: "fftfftf" },
      "a step with one question left out" => { read: "ffffft" },
      "a step that the model does not know" => { sold: "tffffff" }
    ) { |**changed| certify(**changed) }
  end

  def test_a_written_signature_that_holds_nil_is_refused
    taken, printed = certify(SIGNATURES.sub("def new_record?: () -> bool", "def new_record?: () -> bool?"))
    refute taken
    assert_match Contracts::ContractCase::REFUSED, printed
  end
end
