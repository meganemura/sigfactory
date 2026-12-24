# frozen_string_literal: true

# What the handed values contract does on a made-up run: it writes no
# signature, and it stops the run when the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "handed_values"
require_relative "../../../../../lib/sigfactory/library_places"

class HandedValuesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/action_view/record_identifier.rb" => { gem: "actionview-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::HandedValues::SEEN.transform_keys(&:to_sym)

  def test_it_writes_no_signature_and_each_row_names_the_method_itself
    text, = written("handed_values", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    Contracts::HandedValues.place.each { |row| assert_includes row.fetch(:by), row.fetch(:method) }
  end

  # The gem reads the row of a route helper under this name.
  def test_the_row_of_the_route_helpers_is_the_one_the_gem_reads
    rows = Contracts::HandedValues.place.select { "::#{_1.fetch(:method)}" == Sigfactory::LibraryPlaces::ROUTE }
    assert_equal [0, "anchor"], rows.map { _1.fetch(:place) }
    assert_equal [["to_param"], []], rows.map { _1.fetch(:asks) }
  end

  def test_another_answer_of_the_gems_stops_the_run
    assert_raises(RuntimeError) { written("handed_values", text: BEFORE, sources: SOURCES, seen: SEEN.merge("sanitize plain": true)) }
  end
end
