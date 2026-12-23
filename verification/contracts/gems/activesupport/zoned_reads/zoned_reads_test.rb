# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zoned_reads"

class ZonedReadsTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::ZonedReads.gives.to_h { [_1.fetch(:method).delete_prefix("ActiveSupport::TimeWithZone#"), _1] }

  def test_the_types
    results = given.group_by { _2.fetch(:type).split(" -> ").last }.transform_values { |rows| rows.map(&:first).sort }
    assert_equal({
      "::Integer" => %w[day hour mday min mon month nsec sec to_i tv_sec usec wday yday year], "::Float" => %w[to_f], "::Date" => %w[to_date],
      "::String" => %w[httpdate iso8601 rfc2822 rfc3339 rfc822 strftime to_formatted_s to_fs to_s xmlschema],
      "bool" => %w[after? before? between? future? next_day? past? prev_day? today? tomorrow? yesterday?],
      "::ActiveSupport::TimeWithZone" => %w[change], "untyped" => %w[-]
    }, results)
  end

  # A duration has no type, and with an argument the checker does not know
  # it takes the first overload. So the first one of `-` takes no value, and
  # the others that give a time for a number and a duration have no type.
  def test_a_difference_has_a_type_for_a_known_time_alone
    assert_equal ["(bot) -> untyped", "(::Time | ::ActiveSupport::TimeWithZone) -> (::Float | ::Rational)", "(untyped) -> untyped"],
                 given.fetch("-").fetch(:type).split(/ \| (?=\()/)
    assert_empty given.keys & %w[+ since in ago advance]
  end

  # A class below TimeWithZone, a name the app's code may answer, and a
  # method of Time that another body answers each take the type away.
  def test_what_each_type_stands_behind
    rows = given.values
    assert(rows.all? { _1.fetch(:expands) == "zoned_times" && _1.fetch(:closed) && _1.fetch(:library_value) })
    apart = given.except("before?", "after?")
    assert(apart.values.all? { (_1.fetch(:core) & ["Time::<<self#utc", "Time#+"]).size == 2 && _1.fetch(:calls).include?("ActiveSupport::TimeWithZone#utc") })
    assert_includes given.fetch("hour").fetch(:core), "Time#hour"
    assert_equal "<", given.fetch("before?").fetch(:alias_of)
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("zoned_reads", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::ZonedReads::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
