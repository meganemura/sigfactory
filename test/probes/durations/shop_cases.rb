# frozen_string_literal: true

require "date"

# A length of time handed to a method of Ruby's own, which gives another
# class than its signature says, and a value typed as one that answers
# `is_a?` for its number. Each value is what the body gives in a Rails app
# with a default time zone.
# name => [body, value]
LENGTH = "Instance[%w[ActiveSupport::Duration Object ActiveSupport::Tryable Kernel BasicObject]]"
ZONED = "Instance[%w[ActiveSupport::TimeWithZone DateAndTime::Compatibility Comparable Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "an Integer times one" => ["60 * 5.minutes", LENGTH],
  "an Integer minus one" => ["5 - 1.minute", LENGTH],
  "a Float times one" => ["2.0 * 1.day", LENGTH],
  "a Date and hours" => ["Date.today + 1.hour", ZONED],
  "a Date and days (right)" => ["Date.today + 1.day", "Date.today"],
  "a Date and the length of a method" => ["Date.today + gap", ZONED],
  "a Date and a value of no type" => ["Date.today + [gap].first", ZONED],
  "a Date and a sum" => ["Date.today + 1.hour / 1", ZONED],
  "in a hash" => ["{ at: Date.today + 1.hour }.fetch(:at)", ZONED],
  "from a block" => ["[Date.today].map { _1 + 1.hour }.first", ZONED],
  "handed on" => ["(Date.today + 1.hour).then { |t| t }", ZONED],
  "a sum of a list from a Date" => ["[1.hour].sum(Date.today)", ZONED],
  "a Date added to in place" => ["t = Date.today\n    t += 1.hour\n    t", ZONED],
  "a Date added to in a block" => ["t = Date.today\n    1.times { t += 1.hour }\n    t", ZONED],
  "a Date added to in a variable" => ["@day = Date.today\n    @day += 1.hour\n    @day", ZONED],
  "a Date added to under a key" => ["days = { at: Date.today }\n    days[:at] += 1.hour\n    days[:at]", ZONED],
  "a range of dates by hours" => ["(Date.today..).step(1.hour).first(2).last", ZONED],
  "a Time added to in place (right)" => ["t = Time.now\n    t += 1.hour\n    t", "Time.now"],
  "a DateTime and hours" => ["DateTime.now + 1.hour", "DateTime.now"],
  "is_a? Integer" => ["d = 5.minutes\n    d.is_a?(Integer) ? d : \"a\"", LENGTH],
  "kind_of? Numeric in a union" => ["d = [5.minutes, \"a\"].first\n    d.kind_of?(Numeric) ? d : 1.5", LENGTH],
  "a guard by instance_of?" => ["d = 5.minutes\n    return \"a\" unless d.instance_of?(Integer)\n\n    d", LENGTH],
  "a zoned time that is_a? Time" => ["d = Time.current\n    d.is_a?(Time) ? d : \"a\"", ZONED],
  "a zoned time when Time" => ["d = Time.current\n    case d\n    when Time then d\n    else \"a\"\n    end", ZONED],
  "Integer === (right)" => ["Integer === 5.minutes ? 1 : 5.minutes", LENGTH],
  "when Integer (right)" => ["case 5.minutes\n    when Integer then 1\n    else 5.minutes\n    end", LENGTH],
  "grep Integer (right)" => ["[5.minutes].grep(Integer)", "[]"],
  "a number of a library that is given one" => ["http = Net::HTTP.new(\"a\")\n    http.open_timeout = 1.hour\n    http.open_timeout", LENGTH],
  "a library's object that is given one (right)" => ["http = Net::HTTP.new(\"a\")\n    http.read_timeout = 1.hour\n    http", "(require \"net/http\"; Net::HTTP.new(\"a\"))"],
  "the largest of a list" => ["[5, 1.hour].max", LENGTH],
  "a number held between two" => ["5.clamp(1.second, 3.seconds)", LENGTH],
  "a number divided with the rest" => ["90.seconds.divmod(60)", "[1, 30]"],
  "in Integer" => ["d = 5.minutes\n    case d\n    in Integer then d\n    else \"a\"\n    end", "\"a\""],
  "a block that one bounds" => ["Timeout.timeout(5.seconds) { \"a\" }", "\"a\""],
  "a sum of two (right)" => ["5.minutes + 1.day", LENGTH],
  "its number (right)" => ["5.minutes.to_i", "300"],
  "ago (right)" => ["1.day.ago", ZONED],
  "from now (right)" => ["3.months.from_now", ZONED]
}.freeze
GAP = "\n  def gap = 1.hour\n"
SHOP = {
  "write" => FORMS.values.each_with_index.to_h { |(body, _), at| ["app/models/span#{at}.rb", "require \"net/http\"\n\nclass Span#{at}\n  def ask\n    #{body}\n  end\n#{GAP}end\n"] }
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Span#{at}#ask"] }.freeze
