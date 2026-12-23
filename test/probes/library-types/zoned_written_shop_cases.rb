# The variables of a zoned time that hold its time, written by the app: what
# each of its methods gives is then what that value gives. One write takes
# every type of a zoned time away.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/zoned_write_probe.rb" => <<~RUBY
      class ZonedWriteProbe
        Fake = Struct.new(:hour, :utc)

        def got_hour
          at = Time.current
          at.instance_variable_set(:@time, Fake.new("noon"))
          at.hour
        end

        def got_day = Time.current.day
      end
    RUBY
  }
}.freeze
CASES = [
  ["hour of a zoned time that holds another object", nil, "'noon'", "ZonedWriteProbe#got_hour"],
  ["day of a zoned time beside it", nil, "2", "ZonedWriteProbe#got_day"]
].freeze
