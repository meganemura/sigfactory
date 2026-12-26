# frozen_string_literal: true

# What the contract gives the gem: one name for each value the booted app
# gives, with no type of its own. The checker holds the uses its examples
# name, and the contract puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "forwarded_time_methods"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class ForwardedTimeMethodsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SEEN = Contracts::ForwardedTimeMethods::SEEN

  def test_each_name_takes_any_call_and_gives_no_type
    row, *rest = Contracts::ForwardedTimeMethods.answers
    assert_empty rest
    assert_equal ["ActiveSupport::TimeWithZone#%{statement}", "forwarded_time_methods", nil], row.values_at(:method, :expands, :enabled_by)
    assert row.fetch(:type).end_with?(" -> untyped")
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("forwarded_time_methods", text: BEFORE, sources: {}, seen: SEEN)
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
  end

  def test_the_checker_holds_the_uses_of_the_examples
    # The contract adds nothing to the signatures, since the gem ships the
    # names, so the probe is asked as if it had written.
    text, report = written("forwarded_time_methods", text: BEFORE, sources: {}, seen: SEEN)
    assert_equal 1, Contracts::ForwardedTimeMethods.probe(text, report.merge(written: true))
  end

  def test_a_name_that_was_not_sent_on_stops_the_run
    seen = SEEN.merge(declared: { "sent" => false, "complete" => true })
    assert_raises(RuntimeError) { written("forwarded_time_methods", text: BEFORE, sources: {}, seen:) }
  end
end
