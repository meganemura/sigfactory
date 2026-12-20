# frozen_string_literal: true

# What the never blank contract writes on a made-up run, and that it
# writes nothing when no conformance ran or when the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "never_blank"

class NeverBlankTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = Contracts::NeverBlank::FILES.values.uniq.to_h { [_1, { gem: "activesupport-0.0.0", sha256: "f" * 64 }] }.freeze
  SEEN = Contracts::NeverBlank::SEEN.transform_keys(&:to_sym)

  def test_each_owner_is_never_blank_and_always_present
    text, report = written("never_blank", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert report[:written]
    %w[Numeric Time Date DateTime ActiveSupport::TimeWithZone].each do |owner|
      assert_includes text, "class ::#{owner}\n  def blank?: () -> false\n  def present?: () -> true\nend\n"
    end
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("never_blank", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    seen = SEEN.merge(gave: SEEN[:gave].merge("Time" => [true, false]))
    assert_raises(RuntimeError) { written("never_blank", text: BEFORE, sources: SOURCES, seen:) }
  end
end
