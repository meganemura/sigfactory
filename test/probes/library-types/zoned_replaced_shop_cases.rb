# A method of Time that a zoned time's body calls, or one of the zoned
# time's own, with a body of the app's: at the boot, after it, on one
# object, by a name that a list spells, and from a text of code.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_times.rb" => <<~RUBY,
      Time.prepend(Module.new { def strftime(*) = 7 })
      class Time
        def hour = "noon"
      end
      ActiveSupport::TimeWithZone.prepend(Module.new { def usec = nil })
    RUBY
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = Time.current

        def fake
          Time.class_eval { def min = "late" }
          Time.define_method(:sec) { nil }
          %w[yday].each { |name| Time.send(:define_method, name) { :odd } }
          Time.class_eval("def wday = :odd")
          Date.class_eval { def ==(other) = "eq" }
          ActiveSupport::TimeWithZone.class_eval { def httpdate = 1 }
        end

        def got_written = at.strftime("%F")
        def got_hour = at.hour
        def got_usec = at.usec
        def got_min = at.min
        def got_sec = at.sec
        def got_yday = at.yday
        def got_wday = at.wday
        def got_day = at.today?
        def got_http = at.httpdate

        def got_year
          time = at
          def time.year = "y"
          time.year
        end

        def got_epoch
          time = at
          time.utc.define_singleton_method(:to_i) { nil }
          time.to_i
        end

        def got_kept = at.month
      end
    RUBY
  }
}.freeze
CASES = [
  ["strftime of Time from a module that an initializer prepends", nil, "7", "ZonedProbe#got_written"],
  ["hour of Time written again in an initializer", nil, "'noon'", "ZonedProbe#got_hour"],
  ["usec of the zoned time from a prepended module", nil, "nil", "ZonedProbe#got_usec"],
  ["min of Time by class_eval in a method", nil, "'late'", "ZonedProbe#got_min"],
  ["sec of Time by define_method in a method", nil, "nil", "ZonedProbe#got_sec"],
  ["yday of Time by a name that a list spells", nil, ":odd", "ZonedProbe#got_yday"],
  ["wday of Time from a text of code", nil, ":odd", "ZonedProbe#got_wday"],
  ["today? with a == of Date of the app's", nil, "'eq'", "ZonedProbe#got_day"],
  ["httpdate of the zoned time by class_eval in a method", nil, "1", "ZonedProbe#got_http"],
  ["year of one zoned time", nil, "'y'", "ZonedProbe#got_year"],
  ["to_i of the Time that one zoned time holds", nil, "nil", "ZonedProbe#got_epoch"],
  ["month, which nothing replaces", nil, "2", "ZonedProbe#got_kept"]
].freeze
