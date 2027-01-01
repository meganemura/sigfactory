# frozen_string_literal: true

# What the contract gives the gem: a String. It puts nothing on the
# pipeline's sheets, and stops where the conformance saw another value.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_ids"

class RecordIdsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SEEN = Contracts::RecordIds::SEEN

  def test_the_gem_gets_a_string
    assert_equal [["ActionView::RecordIdentifier#dom_id", "(untyped record_or_class, ?untyped prefix) -> ::String"]], Contracts::RecordIds.gives.map { _1.values_at(:method, :type) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("record_ids", text: BEFORE, sources: {}, seen: { given: SEEN })
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
  end

  def test_another_value_stops_the_run
    assert_raises(RuntimeError) { written("record_ids", text: BEFORE, sources: {}, seen: { given: SEEN.merge("a class" => "NilClass") }) }
  end
end
