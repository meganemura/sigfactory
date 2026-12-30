# frozen_string_literal: true

require "date"

# The methods of the shipped contracts on dates, times, zoned times, and
# lengths of time, one call each.
# A type that the shop writes for one of these calls and that does not hold what
# Active Support gives is a HOLE here. It is no list of every such pair. The
# shop withholds the type of a few, such as last_weekday, and its case holds
# what the shop gets in its place. A contract's own certificate does not see
# such a type where the gem's is written apart. The values have the classes
# that the booted shop gave.
moved = lambda do |receiver, calls, value|
  calls.map { ["#{receiver}.#{_1}", value] }
end
zoned = "Instance[%w[ActiveSupport::TimeWithZone DateAndTime::Compatibility Comparable Object]]"
length = "Instance[%w[ActiveSupport::Duration Object]]"

FORMS = [
  *moved.("Date.today", %w[
    at_beginning_of_month at_beginning_of_quarter at_beginning_of_week at_beginning_of_year at_end_of_month at_end_of_quarter
    at_end_of_week at_end_of_year
  ], "Date.today"),
  *moved.("Date.today", %w[
    beginning_of_year yesterday last_month last_quarter last_week last_weekday
    last_year next_quarter next_weekday prev_quarter prev_weekday prev_week
  ], "Date.today"),
  *moved.("Date.today", ["months_ago(2)", "months_since(2)", "weeks_since(2)", "years_ago(2)", "years_since(2)", "next_occurring(:monday)", "prev_occurring(:monday)"], "Date.today"),
  *moved.("Date.today", %w[all_week], "Date.today..Date.today"),
  *moved.("Date.today", %w[on_weekday?], "true"),
  *moved.("Time.now", %w[
    at_beginning_of_day at_beginning_of_hour at_beginning_of_minute at_beginning_of_month at_beginning_of_quarter at_beginning_of_week
    at_beginning_of_year at_end_of_day at_end_of_hour at_end_of_minute at_end_of_month at_end_of_quarter
    at_end_of_week at_end_of_year
  ], "Time.now"),
  *moved.("Time.now", %w[
    beginning_of_hour beginning_of_minute beginning_of_month beginning_of_quarter beginning_of_week beginning_of_year
    end_of_hour end_of_minute end_of_month end_of_quarter end_of_week end_of_year
  ], "Time.now"),
  *moved.("Time.now", %w[
    last_month last_quarter last_week last_weekday last_year next_quarter
    next_week next_weekday next_day next_month next_year prev_quarter
    prev_week prev_weekday prev_day prev_month prev_year
  ], "Time.now"),
  *moved.("Time.now", %w[at_midday at_middle_of_day at_midnight at_noon midday middle_of_day midnight noon monday sunday tomorrow yesterday end_of_day], "Time.now"),
  *moved.("Time.now", ["days_ago(2)", "days_since(2)", "months_ago(2)", "months_since(2)", "weeks_ago(2)", "weeks_since(2)", "years_ago(2)", "years_since(2)"], "Time.now"),
  *moved.("Time.now", ["advance(days: 1)", "ago(1)", "change(hour: 1)", "in(1)", "since(1)", "next_occurring(:monday)", "prev_occurring(:monday)"], "Time.now"),
  *moved.("Time.now", %w[all_week all_month all_quarter all_year], "Time.now..Time.now"),
  *moved.("Time.now", %w[on_weekday? on_weekend?], "true"),
  *moved.("Time.now", %w[quarter seconds_until_end_of_day], "1"),
  *moved.("Time.now", %w[seconds_since_midnight], "1.5"),
  *moved.("Time.current", ["after?(Time.now)", "future?", "next_day?", "prev_day?", "tomorrow?", "yesterday?"], "true"),
  *moved.("Time.current", %w[mday mon nsec tv_sec], "1"),
  *moved.("Time.current", %w[rfc2822 rfc822 rfc3339 to_formatted_s xmlschema], "'2024-02-29'"),
  *moved.("Time.zone", %w[yesterday], "Date.today"),
  *moved.("Date", %w[yesterday], "Date.today"),
  *moved.("2", %w[years fortnight fortnights weeks], length),
  *moved.("2", %w[days hours week], length),
  ["1.day.-@", length],
  ["1.day % 5.minutes", length],
  *moved.("1.day", %w[before after until], zoned),
  ["Time.zone.local(2024, 1, 1)", zoned],
  *moved.("Time.zone", ["at(0)", "now"], zoned),
  *moved.("Time.zone", %w[today tomorrow], "Date.today"),
  *moved.("Date", %w[tomorrow], "Date.today"),
  *moved.("Date.today", %w[
    beginning_of_quarter end_of_month end_of_quarter end_of_year monday sunday next_week next_month tomorrow
  ], "Date.today"),
  *moved.("Date.today", %w[all_month all_year], "Date.today..Date.today"),
  *moved.("Date.today", %w[quarter], "1"),
  *moved.("Time.now", %w[all_day], "Time.now..Time.now"),
  *moved.("Time.current", %w[
    noon middle_of_day beginning_of_week beginning_of_month beginning_of_quarter end_of_week end_of_month
    monday sunday tomorrow next_month
  ], zoned),
  *moved.("Time.current", ["advance(days: 1)", "ago(1)", "weeks_ago(2)", "days_since(2)", "all_day.first", "all_quarter.first", "all_year.first"], zoned),
  *moved.("Time.current", %w[on_weekend?], "true"),
  *moved.("Time.current", ["in(1)"], zoned),
  *moved.("Time.current", %w[
    at_beginning_of_day at_beginning_of_hour at_beginning_of_minute at_beginning_of_month at_beginning_of_quarter at_beginning_of_week
    at_beginning_of_year at_end_of_day at_end_of_hour at_end_of_minute at_end_of_month at_end_of_quarter
    at_end_of_week at_end_of_year at_midday at_middle_of_day at_midnight at_noon
    midday midnight beginning_of_minute beginning_of_year end_of_day yesterday
    last_month last_quarter last_week last_year next_day next_quarter
    prev_day prev_month prev_quarter prev_week prev_year
  ], zoned),
  *moved.("Time.current", ["months_ago(2)", "months_since(2)", "weeks_since(2)", "years_ago(2)", "years_since(2)", "next_occurring(:monday)", "prev_occurring(:monday)"], zoned),
  ["Time.current.all_week.first", zoned],
  *moved.("Time.current", %w[on_weekday?], "true"),
  *moved.("Time.current", %w[seconds_until_end_of_day], "1")
].freeze
SHOP = {
  "write" => {
    "app/models/named_time.rb" => "class NamedTime\n#{FORMS.each_with_index.map { |(body, _), at| "  def value#{at} = #{body}\n" }.join}end\n"
  }
}.freeze
CASES = FORMS.each_with_index.map { |(body, value), at| [body, nil, value, "NamedTime#value#{at}"] }.freeze
