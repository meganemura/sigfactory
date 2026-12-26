# What two times and a change give, with an argument whose class the
# checker knows and with one that it does not.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/difference_probe.rb" => <<~RUBY
      class DifferenceProbe
        def at = Time.current
        def odd = ActiveSupport::TimeWithZone.new(nil, Time.zone, DateTime.new(2024, 2, 29))
        def any = [at, 1.day].sample

        def between = at - at
        def of_ruby = at - Time.now
        def of_odd = odd - odd
        def of_number = at - 1
        def of_span = at - 1.day
        def of_any = at - any
        def of_either = at - (rand > 0.5 ? at : 3)
        def of_block = [1.day].map { |span| at - span }.first
        def of_splat = at.-(*[1])
        def moved = at.change(hour: 1)
        def moved_zone = at.change(zone: "Asia/Tokyo")
      end
    RUBY
  }
}.freeze
CASES = [
  ["a zoned time minus a zoned time", nil, "1.5", "DifferenceProbe#between"],
  ["a zoned time minus a Time", nil, "1.5", "DifferenceProbe#of_ruby"],
  ["two zoned times that hold a DateTime", nil, "0r", "DifferenceProbe#of_odd"],
  ["minus a number", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "DifferenceProbe#of_number"],
  ["minus a duration", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "DifferenceProbe#of_span"],
  ["minus a value of either kind", nil, "Object.new", "DifferenceProbe#of_any"],
  ["minus a time or a number", nil, "Object.new", "DifferenceProbe#of_either"],
  ["minus what a block is given", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "DifferenceProbe#of_block"],
  ["minus a splat", nil, "Object.new", "DifferenceProbe#of_splat"],
  ["change", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "DifferenceProbe#moved"],
  ["change to another zone", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "DifferenceProbe#moved_zone"]
].freeze
