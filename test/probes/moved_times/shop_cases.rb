# frozen_string_literal: true

# What a moved time is, where nothing in the app replaces a method that its
# type stands on. Each value is what the body gives in the booted shop.
# name => [body, value]
Z = "Time.zone.now"
FORMS = {
  "a sum of a zoned time (right)" => ["Time.current + 1.day", Z],
  "since of a zoned time (right)" => ["Time.current.since(1.month)", Z],
  "a zoned day (right)" => ["Time.current.beginning_of_day", Z],
  "a zoned week by a name (right)" => ["Time.current.next_week(:friday, same_time: true)", Z],
  "a zoned month as a range (right)" => ["Time.current.all_month", "Time.current.all_month"],
  "a zoned count (right)" => ["Time.current.days_ago(3)", Z],
  "a zoned quarter (right)" => ["Time.current.quarter", "1"],
  "a plain day (right)" => ["Time.now.beginning_of_day", "Time.now"],
  "a plain month (right)" => ["Time.now.end_of_month", "Time.now"],
  "a date's week (right)" => ["Date.current.beginning_of_week", "Date.current"],
  "a date's months as a range (right)" => ["Date.current.all_quarter", "Date.current.all_quarter"],
  "a date's weekend (right)" => ["Date.current.on_weekend?", "true"],
  "a date in a zone (right)" => ["Date.current.in_time_zone(\"UTC\")", Z],
  "a DateTime moved (right)" => ["DateTime.now.tomorrow", "DateTime.now"],
  "a date moved by a length of hours" => ["Date.current.days_since(1.hour)", "Date.current.days_since(1.hour)"],
  "a date moved by a value of no type" => ["Date.current.days_since([1.hour].first)", "Date.current.days_since(1.hour)"],
  "a date moved by a count of a method" => ["Date.current.weeks_ago(gap)", "Date.current.days_since(1.hour)"],
  "the day of a date" => ["Date.current.all_day", "Date.current.all_day"],
  "the start of a date" => ["Date.current.beginning_of_day", Z],
  "the start of a DateTime held as a date" => ["[Date.current, DateTime.now].last.beginning_of_day", "DateTime.now"],
  "a zone that is nil" => ["Time.now.in_time_zone(nil)", "Time.now"],
  "a zone that may be nil" => ["Time.now.in_time_zone([nil].first)", "Time.now"],
  "a class below Date (right)" => ["Day.today.beginning_of_month", "Date.current"],
  "a class below Time (right)" => ["Tick.now.beginning_of_month", "Time.now"],
  "a class below Date adds (right)" => ["Day.today.tomorrow", "Day.today"]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h do |(_, (body, _)), at|
    ["app/models/moved#{at}.rb", "class Moved#{at}\n  def value\n    #{body}\n  end\n\n  def gap = 1.hour\nend\n"]
  end.merge("app/models/day.rb" => "class Day < Date\nend\n", "app/models/tick.rb" => "class Tick < Time\nend\n")
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Moved#{at}#value"] }.freeze
