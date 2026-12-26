# frozen_string_literal: true

# What the contract of presence, presence_in, and in? writes on a made-up
# run, and that it writes nothing when no conformance ran or when the
# conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "kept_values"

class KeptValuesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = [Contracts::KeptValues::BLANK_FILE, Contracts::KeptValues::INCLUSION_FILE].to_h { [_1, { gem: "activesupport-0.0.0", sha256: "f" * 64 }] }.freeze
  SEEN = Contracts::KeptValues::SEEN.transform_keys(&:to_sym)

  def test_a_value_comes_back_or_nil
    text, report = written("kept_values", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert report[:written]
    assert_includes text, "  def presence: () -> self?\n"
    assert_includes text, "  def presence_in: (untyped another_object) -> self?\n"
    assert_includes text, "::String another_object) -> bool | (untyped another_object) -> untyped\n"
  end

  # RBS takes a method of a class once.
  def test_presence_is_left_to_the_contract_that_wrote_it
    text, = written("kept_values", text: BEFORE, sources: SOURCES, seen: SEEN, report: { contracts: { strong_parameters: { written: true } } })
    refute_includes text, "def presence:"
    assert_includes text, "  def presence_in: (untyped another_object) -> self?\n"
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("kept_values", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    seen = SEEN.merge(kept: SEEN[:kept].merge("text" => "another"))
    assert_raises(RuntimeError) { written("kept_values", text: BEFORE, sources: SOURCES, seen:) }
  end
end
