# frozen_string_literal: true

# Moves times, dates, and times of three zones with each method of the
# contract, across a change of a zone's clock and with a zoned time that
# holds a DateTime, by whole and broken counts. It puts back the zone and the
# default it found.

require_relative "../../../conformance"

Contracts::Conformance.run("moved_times", plan: :required) do |check|
  require "active_support/all"

  zoned = ActiveSupport::TimeWithZone
  name = ->(value) { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(value)) }
  classes = Hash.new { |all, method| all[method] = [] }
  own = ActiveSupport::IsolatedExecutionState[:time_zone]
  default = Time.zone_default
  # The methods, by who writes them.
  spans = %w[day week month quarter year]
  days = %w[midnight at_midnight at_beginning_of_day middle_of_day midday noon at_midday at_noon at_middle_of_day end_of_day at_end_of_day beginning_of_day] +
    %w[beginning_of_hour end_of_hour beginning_of_minute end_of_minute].flat_map { [_1, "at_#{_1}"] } + %w[day month year].flat_map { ["prev_#{_1}", "next_#{_1}"] } + %w[seconds_until_end_of_day]
  calendar = %w[yesterday tomorrow monday sunday next_week prev_week last_week next_weekday prev_weekday last_weekday next_quarter prev_quarter last_quarter last_month last_year next_occurring prev_occurring
    on_weekend? on_weekday? quarter] + %w[days weeks months years].flat_map { ["#{_1}_ago", "#{_1}_since"] } + spans.map { "all_#{_1}" } +
    spans.drop(1).flat_map { |span| ["beginning_of_#{span}", "end_of_#{span}"] }.flat_map { [_1, "at_#{_1}"] }
  methods = { "Time" => [*days, *calendar, "seconds_since_midnight", "in_time_zone", "change", "advance", "since", "in", "ago"], "Date" => [*calendar, "in_time_zone"],
    "DateTime" => [*calendar, "in_time_zone"],
    zoned.name => [*days, *calendar, "in_time_zone", "+", "since", "in", "ago", "advance"] }
  lengths = [0, 1, -3, 1.5, Rational(1, 3), 90.seconds, 2.hours, 1.month, 1.year + 3.days, -1.day]
  counts = [0, 1, -3, 40]
  given = lambda do |on, method|
    case method
    when "change" then [[{}], [{ hour: 1 }], [{ year: 2020, nsec: 5 }], [{ offset: "+09:00" }]].take(on == "Time" ? 4 : 3)
    when "advance" then [[{}], [{ days: 1 }], [{ weeks: 1.5, hours: 2 }], [{ months: -1, seconds: 0.5 }]]
    when "+", "since", "in", "ago" then lengths.map { [_1] }
    when /_(?:ago|since)\z/ then (on == zoned.name ? counts + [1.day, 2.5] : counts).map { [_1] }
    when /\A(?:prev|next)_(?:day|month|year)\z/ then [[], [3], [-1]]
    when "next_week", "prev_week", "last_week" then [[], [:friday], [:sunday, { same_time: true }]]
    when "beginning_of_week", "end_of_week", "at_beginning_of_week", "at_end_of_week", "all_week" then [[], [:sunday]]
    when "in_time_zone" then [[], ["Hawaii"], [Time.find_zone!("Europe/Paris")]]
    when "next_occurring", "prev_occurring" then [[:monday], [:sunday]]
    else [[]]
    end
  end
  # January the first of 2027 is a Friday, so the days hold a weekend.
  plain = [Time.utc(2024, 2, 29, 12, 30, 15.5r), Time.new(2024, 3, 10, 1, 59, 59, "-05:00"), Time.local(2026, 12, 31, 23, 59, 59), Time.utc(2027, 1, 2), Time.at(0)]
  dates = [Date.new(2024, 2, 29), Date.new(2024, 3, 9), Date.new(2026, 12, 31), Date.new(1970, 1, 1)]
  receivers = { "Time" => plain, "Date" => dates, "DateTime" => [*dates.map { DateTime.new(_1.year, _1.month, _1.day, 23, 30, 15.5r) }, DateTime.new(2024, 3, 10, 1, 0, 0, "-05:00")] }
  check.observing do
    Time.zone_default = Time.find_zone!("UTC")
    ["UTC", "Asia/Tokyo", "America/New_York"].each do |zone|
      Time.zone = zone
      receivers[zoned.name] = [*plain.map(&:in_time_zone), Time.zone.local(2024, 3, 10, 2, 30), Time.zone.local(2024, 11, 3, 1, 30), zoned.new(nil, Time.zone, DateTime.new(2024, 3, 10, 2, 30, 0))]
      methods.flat_map { |on, names| names.map { [on, _1] } }.each do |on, called|
        receivers.fetch(on).product(given.(on, called)).each do |receiver, arguments|
          options = arguments.last.is_a?(Hash) && called.end_with?("_week") ? arguments.last : {}
          value = receiver.public_send(called, *(options.empty? ? arguments : arguments[0..-2]), **options)
          classes["#{on}##{called}"] |= [Range === value ? "Range of #{[value.begin, value.end].map(&name).uniq.join(" and ")}" : name.(value)]
        end
      end
    end
  ensure
    ActiveSupport::IsolatedExecutionState[:time_zone] = own
    Time.zone_default = default
  end
  # Why a count has its type for an Integer alone, and all_day no type for its ends.
  check.holds("hours make a time of a date") { zoned === Date.new(2024, 2, 29).days_since(1.hour).in_time_zone && !(Date === Date.new(2024, 2, 29).days_since(1.hour)) }
  check.holds("a class below Date moves to a plain Date") { Date.equal?(Class.new(Date).new(2024, 2, 29).beginning_of_month.class) }
  check.holds("a time with neither a zone nor a supplied period raises on construction or read") do
    zoned.new(Time.utc(2024), nil).time
    false
  rescue NoMethodError
    true
  end
  check.saw(classes: classes.transform_values(&:sort).sort.to_h)
end
