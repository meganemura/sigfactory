# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "durations"

class DurationsTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::Durations.gives.to_h { [_1.fetch(:method), _1] }

  def test_the_types
    results = given.group_by { _2.fetch(:type) }.transform_values { |rows| rows.map { _1.first.split("::").last }.sort }
    assert_equal({
      "() -> ::ActiveSupport::Duration" => %w[Duration#-@ Integer#month Integer#months Integer#year Integer#years Numeric#day Numeric#days Numeric#fortnight Numeric#fortnights
                                              Numeric#hour Numeric#hours Numeric#minute Numeric#minutes Numeric#second Numeric#seconds Numeric#week Numeric#weeks],
      "(untyped) -> ::ActiveSupport::Duration" => %w[Duration#% Duration#* Duration#+ Duration#-], "() -> ::Integer" => %w[Duration#to_i],
      "() -> ::ActiveSupport::TimeWithZone | (untyped) -> untyped" => %w[Duration#after Duration#ago Duration#before Duration#from_now Duration#since Duration#until]
    }, results)
  end

  # A Float has no months, and `/` gives a number for another Duration.
  def test_what_has_no_type
    refute(%w[Numeric#months Float#months ActiveSupport::Duration#/ ActiveSupport::Duration#coerce].any? { given.key?(_1) })
  end

  # With no zone, 5.minutes.ago is a plain Time.
  def test_a_time_stands_behind_the_zone_of_the_app
    gates = given.transform_values { _1[:expands] }
    assert_equal %w[after ago before from_now since until].map { "ActiveSupport::Duration##{_1}" }, gates.select { _2 == "current_time" }.keys.sort
    assert_equal ["current_time", nil], gates.values.uniq.sort_by(&:to_s).reverse
    assert(given.values.all? { _1.fetch(:closed) && _1.fetch(:library_value) })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("durations", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::Durations::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
