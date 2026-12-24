# frozen_string_literal: true

# What the contract of a record's state writes on a made-up run, that the
# checker holds the uses its examples name against that text, and that it
# writes nothing when no conformance ran, or when the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_states"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class RecordStatesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "module ::ActiveRecord\nend\nmodule ::ActiveRecord::Core\nend\nmodule ::ActiveRecord::Persistence\nend\nmodule ::ActiveRecord::AutosaveAssociation\nend\n"
  SEEN = { steps: Contracts::RecordStates::SEEN }.freeze
  SOURCES = %w[core persistence transactions autosave_association].to_h { ["lib/active_record/#{_1}.rb", { gem: "activerecord-0.0.0", sha256: "f" * 64 }] }.freeze

  def test_each_question_gives_a_bool
    text, report = written("record_states", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert report[:written]
    assert_includes text, "module ::ActiveRecord::Core\n  def readonly?: () -> bool\nend\n"
    assert_includes text, "module ::ActiveRecord::AutosaveAssociation\n  def marked_for_destruction?: () -> bool\nend\n"
    %w[new_record? destroyed? previously_new_record? persisted? previously_persisted?].each { assert_includes text, "  def #{_1}: () -> bool\n" }
    assert_equal Contracts::RecordStates.assumptions, report[:assumptions]
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("record_states", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 2, Contracts::RecordStates.probe(text, report)
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("record_states", text: BEFORE)
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = { steps: SEEN.fetch(:steps).merge("saved" => "?ftfftf") }
    assert_raises(RuntimeError) { written("record_states", text: BEFORE, sources: SOURCES, seen:) }
  end
end
