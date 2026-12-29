# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "moved_times"

class MovedTimesTest < Minitest::Test
  include Contracts::ContractCase

  ZONED = "ActiveSupport::TimeWithZone"

  def given = Contracts::MovedTimes.gives.to_h { [_1.fetch(:method), _1] }

  def sent = Contracts::MovedTimes.answers.to_h { [_1.fetch(:method), _1] }

  def test_zoned_moves_guard_the_stored_zone
    %w[+ since in ago advance in_time_zone].each do |name|
      assert_includes given.fetch("#{ZONED}##{name}").fetch(:variables), "@time_zone"
    end
  end

  def test_the_types
    assert_equal ["(untyped) -> ::ActiveSupport::TimeWithZone"] * 5, given.values_at(*%w[+ since in ago advance].map { "#{ZONED}##{_1}" }).map { _1.fetch(:type) }
    assert_equal ["() -> ::Time", "() -> ::Time", "(?untyped) -> ::Time", "() -> ::Float"],
                 given.values_at("Time#beginning_of_day", "Time#noon", "Time#next_month", "Time#seconds_since_midnight").map { _1.fetch(:type) }
    %w[Time Date].each do |on|
      calendar = { "tomorrow" => "() -> ::#{on}", "at_beginning_of_week" => "(?untyped) -> ::#{on}", "next_week" => "(?untyped, ?same_time: untyped) -> ::#{on}", "all_month" => "() -> ::Range[::#{on}]",
        "all_day" => "() -> ::Range[untyped]", "quarter" => "() -> ::Integer", "on_weekend?" => "() -> bool", "days_ago" => "(bot) -> untyped | (::Integer) -> ::#{on} | (untyped) -> untyped" }
      assert_equal calendar, calendar.keys.to_h { [_1, given.fetch("#{on}##{_1}").fetch(:type)] }
      # Both answer it with the def of the module that they mix in.
      assert(calendar.keys.all? { given.fetch("#{on}##{_1}").fetch(:answered_by) == "DateAndTime::Calculations" })
    end
  end

  # The def of Time says what a zoned time gives in its zone, and stands
  # behind it.
  def test_what_a_zoned_time_sends_to_its_time
    moves = { "beginning_of_day" => "() -> ::#{ZONED}", "days_ago" => "(untyped) -> ::#{ZONED}", "all_day" => "() -> ::Range[::#{ZONED}]", "quarter" => "() -> ::Integer", "next_day" => "(?untyped) -> ::#{ZONED}" }
    assert_equal moves, moves.keys.to_h { [_1, sent.fetch("#{ZONED}##{_1}").fetch(:type)] }
    assert_equal ["Time#beginning_of_day", "Time#all_day"], sent.values_at("#{ZONED}#beginning_of_day", "#{ZONED}#all_day").map { _1.fetch(:where_typed) }
    refute(sent.values.any? { _1.fetch(:type).match?(/\bself\b|-> ::Time\b/) })
  end

  # What a zoned time writes itself is no name that it sends on, and a
  # DateTime counts its seconds as another class.
  def test_what_is_left_out
    assert_empty %w[change advance since in ago + - seconds_since_midnight].map { "#{ZONED}##{_1}" } & sent.keys
    assert_empty %w[Date#beginning_of_day Date#since Time#+ Time#first_hour DateAndTime::Calculations#tomorrow] & given.keys
  end

  # A Date, a Time, and a DateTime each answer a step with a def of their
  # own, and any other body there takes the type away.
  def test_each_step_of_each_class_is_asked
    week = given.fetch("Date#beginning_of_week").fetch(:core)
    assert_empty %w[Time Date DateTime].product(%w[days_ago days_to_week_start advance wday]).map { _1.join("#") } - week
    assert_includes week, "DateTime#midnight"
    refute_includes week, "Date#midnight"
    assert(given.values.all? { _1.fetch(:closed) && _1.fetch(:library_value) })
    assert_equal %w[default_time_zone zoned_times], given.values.map { _1[:expands] }.uniq.sort_by(&:to_s)
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("moved_times", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::MovedTimes::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
