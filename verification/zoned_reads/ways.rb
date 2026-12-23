# frozen_string_literal: true

# Asks Active Support itself which calls give a zoned time that holds a
# DateTime, and what each method of the paper's table gives. Every public
# method of a zoned time, of what a zoned time forwards to, of a zone, and
# of the values that turn into one runs with every argument of a list.
#
#   ruby ways.rb            in a bundle with activesupport and tzinfo
require "active_support/all"; require "yaml"; require "set"
Time.zone = ENV.fetch("ZONE", "Tokyo")
TWZ = ActiveSupport::TimeWithZone
UTC = Time.utc(2024, 2, 29, 12, 30, 15.5r)
dates = { "DateTime" => DateTime.new(2024, 2, 29, 1, 2, 3), "DateTime with an offset" => DateTime.new(2024, 2, 29, 1, 2, 3, "+9"), "Date" => Date.new(2024, 2, 29) }
ARGUMENTS = {
  "nothing" => [], "1" => [1], "-1.5" => [-1.5], "a Rational" => [1/3r], "a text number" => ["5"], "a text" => ["2024-01-01 00:00"], "a format" => ["%F"], "a symbol" => [:monday], "nil" => [nil], "true" => [true], "seconds" => [5.seconds], "a month" => [1.month], "a month and seconds" => [1.month + 5.seconds],
  "a Time" => [UTC], "a zoned time" => [Time.zone.now], **dates.transform_values { [_1] }, "a zone" => [ActiveSupport::TimeZone["UTC"]], "a zone's name" => ["UTC"], "days:" => [{ days: 1 }], "hours:" => [{ hours: 1 }], "days: and seconds:" => [{ days: 1, seconds: 1.5 }], "seconds: a text" => [{ days: 1, seconds: "5" }], "month:" => [{ month: 1 }],
  "offset:" => [{ offset: "+01:00" }], "zone:" => [{ zone: "UTC" }], "nsec:" => [{ nsec: 5 }], "two" => [1, 2], "a DateTime and a zone" => [dates["DateTime"], "UTC"], "a DateTime and nil" => [dates["DateTime"], nil], "a text and a DateTime" => ["10:00", dates["DateTime"]], "a text, a format" => ["2024", "%Y"], "a text, a format, a DateTime" => ["10", "%H", dates["DateTime"]],
  "a name" => [:to_datetime], "a name and a DateTime" => [:itself, dates["DateTime"]]
}.freeze
def inside(value) = [value.instance_variable_get(:@utc), value.instance_variable_get(:@time), value.utc, value.time].compact.map(&:class).uniq
def zoned(value, deep = 0)
  case value
  when TWZ then [value]
  when Array then deep > 2 ? [] : value.flat_map { zoned(_1, deep + 1) }
  when Range then [value.begin, value.end].flat_map { zoned(_1, deep + 1) }
  else []
  end
rescue StandardError then []
end
SKIP = %i[instance_variable_set remove_instance_variable instance_eval instance_exec send public_send __send__ display sleep freeze extend initialize exit abort fork gets binding irb pry debugger method_missing instance_variables methods].freeze
MAKES = {
  "a zoned time" => -> { UTC.in_time_zone }, "one from a local time" => -> { Time.zone.local(2024, 2, 29, 12) }, "one from a DateTime" => -> { DateTime.new(2024, 2, 29, 1).in_time_zone }, "one from a DateTime with an offset" => -> { DateTime.new(2024, 2, 29, 1, 2, 3, "+9").in_time_zone },
  "one from a Date" => -> { Date.new(2024, 2, 29).in_time_zone }, "one in UTC" => -> { UTC.in_time_zone("UTC") }, "one loaded" => -> { Marshal.load(Marshal.dump(UTC.in_time_zone)) }, "one from YAML" => -> { YAML.unsafe_load(UTC.in_time_zone.to_yaml) },
  "a zone" => -> { Time.zone }, "a Time" => -> { UTC.dup }, "a local Time" => -> { UTC.getlocal }, "Time" => -> { Time }, "a DateTime" => -> { DateTime.new(2024, 2, 29, 1) }, "a Date" => -> { Date.new(2024, 2, 29) }, "DateTime" => -> { DateTime }, "Date" => -> { Date }, "a duration" => -> { 1.month + 5.seconds }, "a text" => -> { "2024-01-01 10:00".dup }, "a Float" => -> { 1.5 }
}.freeze
found = Hash.new { |all, k| all[k] = [] }; given = Hash.new { |all, k| all[k] = Hash.new { |inner, c| inner[c] = [] } }; ran = 0
MAKES.each do |what, make|
  object = make.call
  names = object.public_methods - Object.instance_methods.first(0) - SKIP
  names |= object.time.public_methods - SKIP if object.is_a?(TWZ) && object.instance_of?(TWZ)
  names.uniq.sort.each do |name|
    next if name.end_with?("=") && !%w[== === != <= >=].include?(name.to_s) || %i[now_with_mock].include?(name)

    ARGUMENTS.each do |how, arguments|
      keywords = arguments.last.is_a?(Hash) ? [arguments[0...-1], arguments.last] : [arguments, {}]
      [[arguments, {}], (keywords unless keywords.last.empty?)].compact.each do |plain, words|
        self_ = make.call
        value = self_.public_send(name, *plain, **words)
        ran += 1
        given[name][value.class] << "#{what}.#{name}(#{how})" if self_.is_a?(TWZ)
        (zoned(value) + zoned(self_)).each { |one| found[[what, name]] << how unless (inside(one) - [Time]).empty? }
      rescue Exception => e # rubocop:disable Lint/RescueException
        raise if e.is_a?(Interrupt)
      end
    end
  end
end
puts "#{ran} calls gave a value on Active Support #{ActiveSupport.version}, Ruby #{RUBY_VERSION}"
puts "a zoned time that holds no Time: #{found.size}"
found.each { |(what, name), how| puts "  #{what}.#{name} with #{how.uniq.join(", ")}" }
TABLE = {
  Integer => %i[year mon month day mday wday yday hour min sec usec nsec to_i tv_sec], Float => %i[to_f], Date => %i[to_date], String => %i[to_s httpdate rfc2822 rfc822 strftime xmlschema iso8601 rfc3339 to_fs to_formatted_s],
  TrueClass => %i[past? future? today? tomorrow? next_day? yesterday? prev_day? before? after? between?], TWZ => %i[+ since in ago advance change]
}.freeze
TABLE.each { |type, names| names.each { |name| (given[name].keys - [type, (FalseClass if type == TrueClass)]).each { |other| puts "  #{name} is said to give #{type} and gave #{other}: #{given[name][other].uniq.first(4).join("; ")}" } } }
given[:-].each { |type, how| puts "  - gave #{type}: #{how.uniq.map { _1[/\((.*)\)/, 1] }.uniq.join(", ")}" }
