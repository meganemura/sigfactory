# frozen_string_literal: true

# What the contract does on a made-up run: it leaves the signatures as they
# are, gives the gem no type, and stops where the conformance saw another
# result.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "text_results"

class TextResultsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_view/helpers/text_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  RESULTS = Contracts::TextResults::SEEN.fetch(:results)

  def test_it_writes_nothing_and_gives_nothing
    text, report = written("text_results", text: BEFORE, sources: SOURCES, seen: { results: RESULTS })
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
    assert_empty Contracts::TextResults.gives
  end

  def test_no_conformance_leaves_the_contract_open
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("text_results", text: BEFORE)
  end

  def test_another_result_stops_the_run
    other = RESULTS.merge("simple_format" => RESULTS.fetch("simple_format").merge("nil" => "nothing"))
    assert_raises(RuntimeError) { written("text_results", text: BEFORE, sources: SOURCES, seen: { results: other }) }
  end
end
