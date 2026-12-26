# A class below TimeWithZone puts another value where the Time is.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_zoned.rb" => <<~RUBY,
      class Noon
        def hour = "noon"
      end

      class OddZoned < ActiveSupport::TimeWithZone
        def initialize(*)
          super
          @time = Noon.new
        end
      end
    RUBY
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = OddZoned.new(Time.now.utc, Time.zone)
        def got_hour = at.hour
      end
    RUBY
  }
}.freeze
CASES = [
  ["the hour of a class below TimeWithZone", nil, "'noon'", "ZonedProbe#got_hour"]
].freeze
