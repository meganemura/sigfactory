# frozen_string_literal: true

# The ways to a zoned time that holds a DateTime which ways.rb leaves out,
# since they name the class or reach a private step, and what the methods
# give where the app's text replaces a method of Time that their bodies call.
#
#   ruby forms.rb            in a bundle with activesupport and tzinfo
require "active_support/all"; require "yaml"
Time.zone = "Tokyo"
ZONED = ActiveSupport::TimeWithZone
def kind(value) = value == true || value == false ? "bool" : value.class.to_s
def tried = kind(yield)
rescue_with = ->(e) { "raises #{e.class}" }
define_method(:shown) do |name, &make|
  value = make.call
  reads = { "to_i" => -> { value.to_i }, "to_f" => -> { value.to_f }, "sec" => -> { value.sec }, "usec" => -> { value.usec }, "to_date" => -> { value.to_date }, "strftime" => -> { value.strftime("%F") }, "past?" => -> { value.past? }, "+" => -> { value + 1 },
            "minus a Time" => -> { value - Time.now }, "minus a zoned time" => -> { value - Time.current }, "minus itself" => -> { value - value }, "a zoned time minus it" => -> { Time.current - value } }
  puts "#{name}: holds #{value.time.class}; " + reads.map { |read, run| "#{read} #{begin tried(&run) rescue rescue_with.($!) end}" }.join(", ")
end
zero = DateTime.now.new_offset(0)
shown("new(nil, zone, DateTime.now.utc)") { ZONED.new(nil, Time.zone, DateTime.now.utc) }
shown("new(nil, zone, a DateTime of offset 0)") { ZONED.new(nil, Time.zone, zero) }
shown("new(a DateTime, zone)") { ZONED.new(zero, Time.zone) }
shown("Time.current.class.new(nil, zone, a DateTime of offset 0)") { Time.current.class.new(nil, Time.zone, zero) }
shown("Time.current.method_missing(:to_datetime)") { Time.current.method_missing(:to_datetime) }
shown("YAML with time: a DateTime") { YAML.unsafe_load("--- !ruby/object:ActiveSupport::TimeWithZone\nzone: !ruby/object:ActiveSupport::TimeZone\n  name: Asia/Tokyo\ntime: !ruby/object:DateTime 2024-02-29 01:02:03.000000000 Z\n") }
module Moved; def moment = to_datetime.new_offset(0); end
Time.include(Moved)
shown("a method of the app on Time that gives a DateTime") { Time.current.moment }
# The whole table of the paper on a zoned time that holds a DateTime.
TABLE = {
  "Integer" => %i[year mon month day mday wday yday hour min sec usec nsec to_i tv_sec], "Float" => %i[to_f], "Date" => %i[to_date], "String" => %i[to_s httpdate rfc2822 rfc822 strftime xmlschema iso8601 rfc3339 to_fs to_formatted_s],
  "bool" => %i[past? future? today? tomorrow? next_day? yesterday? prev_day? before? after? between?], "ActiveSupport::TimeWithZone" => %i[+ since in ago advance change]
}.freeze
GIVEN = [[], [1], [1.5], [2r], [5.seconds], [1.month], ["%F"], [:db], [:long], [:rfc822], [3], [Time.now], [Time.current], [zero], [Time.now, Time.now], [zero, Time.current], [{ days: 1 }], [{ hours: 1 }], [{ days: 1, hours: 2.5 }], [{ hour: 1 }], [{ offset: "+01:00" }], [{ zone: "UTC" }], [{ usec: 5 }]].freeze
odd = TABLE.flat_map do |type, names|
  names.flat_map { |name| GIVEN.filter_map { |all| (found = tried { ZONED.new(nil, Time.zone, zero).public_send(name, *all) } rescue nil) && found != type && "#{name}(#{all.map(&:class).join(", ")}) gives #{found}" } }
end
puts "", "The table on one that holds a DateTime: #{odd.empty? ? "every value has the type it names" : odd.uniq.join("; ")}"

puts "", "A text that replaces a method of Time:"
{ httpdate: -> { Time.current.httpdate }, hour: -> { Time.current.hour }, strftime: -> { Time.current.strftime("%F") }, to_date: -> { Time.current.to_date }, today?: -> { Time.current.today? }, to_f: -> { Time.current.to_f } }.each do |name, read|
  before = read.call.class
  Time.prepend(Module.new { define_method(name) { |*| :other } })
  puts format("  Time#%-10s the zoned time gives %s, then %s", name, before, read.call.class)
end
