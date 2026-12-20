# frozen_string_literal: true

# The attachment names contract writes nothing on a run itself: its type
# is shipped. A run with no conformance stands on nothing, and a run where
# the gems gave other keys stops.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "attachment_names"

class AttachmentNamesTest < Minitest::Test
  include Contracts::ContractCase

  TEXT = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/active_storage/reflection.rb" => { gem: "activestorage-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::AttachmentNames::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay_as_they_are
    text, report = written("attachment_names", text: TEXT, sources: SOURCES, seen: SEEN)
    assert_equal TEXT, text
    refute report.key?(:unresolved)
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [TEXT, { unresolved: "no conformance ran" }], written("attachment_names", text: TEXT)
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = { keys: SEEN[:keys].merge("crate" => "cover") }
    assert_raises(RuntimeError) { written("attachment_names", text: TEXT, sources: SOURCES, seen:) }
  end
end
