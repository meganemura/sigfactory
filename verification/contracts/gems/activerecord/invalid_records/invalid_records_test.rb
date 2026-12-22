# frozen_string_literal: true

# What the contract gives the gem: the reader, behind the gate that the
# app makes no such error. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "invalid_records"

class InvalidRecordsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_record_stands_where_the_app_makes_no_such_error
    assert_equal [["ActiveRecord::RecordInvalid#record", "() -> ::ActiveRecord::Base", "@record", "passed_records"]],
      Contracts::InvalidRecords.gives.map { _1.values_at(:method, :type, :reads, :expands) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("invalid_records", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::InvalidRecords::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
