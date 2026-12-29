# frozen_string_literal: true

# What the contract does on a made-up run: it leaves the signatures as they
# are, gives the gem no type, and stops where the conformance saw another
# result.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "callback_runs"

class CallbackRunsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/active_record/callbacks.rb" => { gem: "activerecord-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::CallbackRuns::SEEN

  def test_it_writes_nothing_and_gives_nothing
    text, report = written("callback_runs", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
    assert_empty Contracts::CallbackRuns.gives
  end

  def test_no_conformance_leaves_the_contract_open
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("callback_runs", text: BEFORE)
  end

  def test_another_result_stops_the_run
    results = SEEN.fetch(:results)
    other = results.merge("quiet" => results.fetch("quiet").merge("destroy" => [[], true, "record"]))
    assert_raises(RuntimeError) { written("callback_runs", text: BEFORE, sources: SOURCES, seen: SEEN.merge(results: other)) }
  end
end
