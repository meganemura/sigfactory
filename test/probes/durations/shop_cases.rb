# frozen_string_literal: true

# A length of time handed to a method of Ruby's own, which gives another
# class than its signature says, and a value typed as one that answers
# `is_a?` for its number. Each value is what the body gives.
# [name, body]
FORMS = {
  "an Integer times one" => "60 * 5.minutes",
  "an Integer minus one" => "5 - 1.minute",
  "a Float times one" => "2.0 * 1.day",
  "a Date and hours" => "Date.today + 1.hour",
  "a Date and days (right)" => "Date.today + 1.day",
  "a Date and the length of a method" => "Date.today + gap",
  "a Date and a value of no type" => "Date.today + [gap].first",
  "a Date and a sum" => "Date.today + 1.hour / 1",
  "in a hash" => "{ at: Date.today + 1.hour }.fetch(:at)",
  "from a block" => "[Date.today].map { _1 + 1.hour }.first",
  "handed on" => "(Date.today + 1.hour).then { |t| t }",
  "a sum of a list from a Date" => "[1.hour].sum(Date.today)",
  "a Date added to in place" => "t = Date.today\n    t += 1.hour\n    t",
  "a Date added to in a block" => "t = Date.today\n    1.times { t += 1.hour }\n    t",
  "a Date added to in a variable" => "@day = Date.today\n    @day += 1.hour\n    @day",
  "a Date added to under a key" => "days = { at: Date.today }\n    days[:at] += 1.hour\n    days[:at]",
  "a range of dates by hours" => "(Date.today..).step(1.hour).first(2).last",
  "a Time added to in place (right)" => "t = Time.now\n    t += 1.hour\n    t",
  "a DateTime and hours" => "DateTime.now + 1.hour",
  "is_a? Integer" => "d = 5.minutes\n    d.is_a?(Integer) ? d : \"a\"",
  "kind_of? Numeric in a union" => "d = [5.minutes, \"a\"].first\n    d.kind_of?(Numeric) ? d : 1.5",
  "a guard by instance_of?" => "d = 5.minutes\n    return \"a\" unless d.instance_of?(Integer)\n\n    d",
  "a zoned time that is_a? Time" => "d = Time.current\n    d.is_a?(Time) ? d : \"a\"",
  "a zoned time when Time" => "d = Time.current\n    case d\n    when Time then d\n    else \"a\"\n    end",
  "Integer === (right)" => "Integer === 5.minutes ? 1 : 5.minutes",
  "when Integer (right)" => "case 5.minutes\n    when Integer then 1\n    else 5.minutes\n    end",
  "grep Integer (right)" => "[5.minutes].grep(Integer)",
  "a sum of two (right)" => "5.minutes + 1.day",
  "its number (right)" => "5.minutes.to_i",
  "ago (right)" => "1.day.ago",
  "from now (right)" => "3.months.from_now"
}.freeze
GAP = "\n  def gap = 1.hour\n"
SHOP = {
  "write" => FORMS.values.each_with_index.to_h { |body, at| ["app/models/span#{at}.rb", "class Span#{at}\n  def ask\n    #{body}\n  end\n#{GAP}end\n"] }
}.freeze
CASES = FORMS.keys.each_with_index.map { |name, at| [name, nil, "Span#{at}.new.ask", "Span#{at}#ask"] }.freeze
