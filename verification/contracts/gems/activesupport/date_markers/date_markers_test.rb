# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "date_markers"

class DateMarkersTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_marker_depends_on_its_own_body_and_keeps_the_block
    rows = Contracts::DateMarkers.gives
    assert_equal Contracts::DateMarkers::FILES.keys.sort, rows.map { _1.fetch(:method) }.sort
    rows.each do |row|
      assert_equal [row.fetch(:method)], row.fetch(:by)
      assert_equal "() ?{ (untyped) -> untyped } -> true", row.fetch(:type)
      assert row.fetch(:closed)
    end
  end

  def test_the_declarations_come_from_the_gem
    seen = { gave: Contracts::DateMarkers::GAVE, files: Contracts::DateMarkers::FILES }
    text, report = written("date_markers", text: "", sources: {}, seen:)
    assert_equal "", text
    refute report.key?(:unresolved)
  end
end
