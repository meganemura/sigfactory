# frozen_string_literal: true


require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "traveled_time"

class TraveledTimeTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/active_support/testing/time_helpers.rb" => { gem: "activesupport-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::TraveledTime::SEEN

  def test_only_travel_to_gets_a_type
    text, report = written("traveled_time", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
    assert_equal [["ActiveSupport::Testing::TimeHelpers#travel_to", "[A] (untyped, ?with_usec: untyped) ?{ () -> A } -> A?"]],
      Contracts::TraveledTime.gives.map { _1.values_at(:method, :type) }
  end

  def test_no_conformance_leaves_the_contract_open
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("traveled_time", text: BEFORE)
  end

  def test_another_result_stops_the_run
    results = SEEN.fetch(:results)
    other = results.merge("real" => results.fetch("real").merge("travel" => [nil, 2, "Time"]))
    assert_raises(RuntimeError) { written("traveled_time", text: BEFORE, sources: SOURCES, seen: SEEN.merge(results: other)) }
  end
end
