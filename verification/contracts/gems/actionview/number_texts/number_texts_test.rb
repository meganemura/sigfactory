# frozen_string_literal: true

# What the contract does on a made-up run: it leaves the signatures as they
# are, gives the gem no type, and stops where the conformance saw another
# result.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "number_texts"

class NumberTextsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/action_view/helpers/number_helper.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  RESULTS = Contracts::NumberTexts::SEEN.fetch(:results)

  def test_it_writes_nothing_and_gives_nothing
    text, report = written("number_texts", text: BEFORE, sources: SOURCES, seen: { results: RESULTS })
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
    assert_empty Contracts::NumberTexts.gives
  end

  def test_no_conformance_leaves_the_contract_open
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("number_texts", text: BEFORE)
  end

  def test_another_result_stops_the_run
    other = RESULTS.merge("number_to_currency" => RESULTS.fetch("number_to_currency").merge("integer" => "nothing"))
    assert_raises(RuntimeError) { written("number_texts", text: BEFORE, sources: SOURCES, seen: { results: other }) }
  end
end
