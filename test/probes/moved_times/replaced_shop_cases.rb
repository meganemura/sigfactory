# frozen_string_literal: true

# A move of a time that code of the app replaces. Each form has a method of
# its own, and the last two show that the others keep their types.
# name => [body, text beside it, path]
FORMS = {
  "Date is opened" => ["Date.today.tomorrow", "class Date\n  def tomorrow = \"soon\"\nend\n"],
  "Time is opened" => ["Time.now.beginning_of_day", "class Time\n  def beginning_of_day = \"dawn\"\nend\n"],
  "a zoned time sends to it" => ["Time.current.beginning_of_day", ""],
  "a module goes ahead of Date" => ["Date.today.next_month", "module Later\n  def next_month(*) = \"later\"\nend\nDate.prepend(Later)\n"],
  "the calendar is opened" => ["Date.today.monday", "module DateAndTime\n  module Calculations\n    def monday = \"moon\"\n  end\nend\n"],
  "the calendar is opened, on a time" => ["Time.now.monday", ""],
  "a method is written by its name" => ["Time.now.end_of_hour", "Time.define_method(:end_of_hour) { \"late\" }\n"],
  "a class below Date answers it" => ["Moved7::Day.today.end_of_year", "class Moved7::Day < Date\n  def end_of_year = \"party\"\nend\n"],
  "one object answers it" => ["(day = Date.today; def day.next_week(*) = \"never\"; day.next_week)", ""],
  "a zoned time is opened" => ["Time.current.ago(1.day)", "class ActiveSupport::TimeWithZone\n  def ago(other) = \"long\"\nend\n"],
  "a zoned time answers what it sent" => ["Time.current.end_of_quarter", "class ActiveSupport::TimeWithZone\n  def end_of_quarter = \"q\"\nend\n"],
  "an alias" => ["Time.now.middle_of_day", "class Time\n  alias middle_of_day to_s\nend\n"],
  "a refinement" => ["Time.now.all_year", "module Years\n  refine Time do\n    def all_year = \"year\"\n  end\nend\nusing Years\n"],
  "a list of names" => ["Date.today.sunday", "%w[sunday].each { |name| Date.define_method(name) { \"sun\" } }\n"],
  "the current date of one class is opened" => ["[Date, DateTime].last.current", "class DateTime\n  def self.current = \"now\"\nend\n"],
  "nothing replaces it" => ["Date.today.end_of_week", ""]
}.freeze
VALUES = Hash.new("\"x\"").merge("nothing replaces it" => "Date.today").freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h do |(_, (body, beside)), at|
    using = beside.include?("using ")
    ["app/models/moved#{at}.rb", "#{beside if using}class Moved#{at}\n  def value\n    #{body}\n  end\nend\n#{beside unless using}"]
  end
}.freeze
CASES = FORMS.each_with_index.map { |(name, _), at| [name, nil, VALUES[name], "Moved#{at}#value"] }.freeze
