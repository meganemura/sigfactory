# What a time in the app's zone gives: the class that the Time it holds
# gives. A DateTime inside changes none of these.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = Time.current
        def odd = ActiveSupport::TimeWithZone.new(nil, Time.zone, DateTime.new(2024, 2, 29, 1, 2, 3))

        def year = at.year
        def odd_sec = odd.sec
        def epoch = at.to_i
        def seconds = at.to_f
        def date = at.to_date
        def odd_date = odd.to_date
        def written = at.strftime("%F")
        def short = at.to_fs(:short)
        def unknown_format = at.to_fs(:no_such_format)
        def iso = at.iso8601(3)
        def http = at.httpdate
        def past = at.past?
        def day = at.today?
        def before = at.before?(at)
        def inside = at.between?(at, at)
        def later = at - 1
      end
    RUBY
  }
}.freeze
CASES = [
  ["the year of a zoned time", nil, "2026", "ZonedProbe#year"],
  ["the second of one that holds a DateTime", nil, "3", "ZonedProbe#odd_sec"],
  ["to_i", nil, "1", "ZonedProbe#epoch"],
  ["to_f", nil, "1.5", "ZonedProbe#seconds"],
  ["to_date", nil, "require 'date'; Date.new(2024, 2, 29)", "ZonedProbe#date"],
  ["to_date of one that holds a DateTime", nil, "require 'date'; Date.new(2024, 2, 29)", "ZonedProbe#odd_date"],
  ["strftime", nil, "'2024-02-29'", "ZonedProbe#written"],
  ["to_fs with a format", nil, "'29 Feb 01:02'", "ZonedProbe#short"],
  ["to_fs with no such format", nil, "'2024-02-29 01:02:03 UTC'", "ZonedProbe#unknown_format"],
  ["iso8601", nil, "'2024-02-29T01:02:03.000Z'", "ZonedProbe#iso"],
  ["httpdate", nil, "'Thu, 29 Feb 2024 01:02:03 GMT'", "ZonedProbe#http"],
  ["past?", nil, "true", "ZonedProbe#past"],
  ["today?", nil, "true", "ZonedProbe#day"],
  ["before?", nil, "false", "ZonedProbe#before"],
  ["between?", nil, "true", "ZonedProbe#inside"],
  ["a zoned time minus a number", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "ZonedProbe#later"]
].freeze
