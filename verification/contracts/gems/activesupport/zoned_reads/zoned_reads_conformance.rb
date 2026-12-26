# frozen_string_literal: true

# Makes zoned times in the ways that Rails does, in three zones, one of them
# at the hour that a zone skips and one that holds a DateTime, and calls
# each method of the table on each. It puts back the zone it found.

require_relative "../../../conformance"

Contracts::Conformance.run("zoned_reads", plan: :required) do |check|
  require "active_support/all"

  zoned = ActiveSupport::TimeWithZone
  utc = Time.utc(2024, 2, 29, 12, 30, 15.5r)
  arguments = { "strftime" => [["%F %Z"], ["%%"]], "to_fs" => [[], [:db], [:long_ordinal], [:nothing]], "to_formatted_s" => [[], [:db]], "xmlschema" => [[], [3], [nil]],
    "iso8601" => [[], [6]], "rfc3339" => [[]], "before?" => [[utc], [Time.current]], "after?" => [[utc], [Time.current]], "between?" => [[utc - 1, utc + 1], [utc + 1, utc + 2]],
    "change" => [[{}], [{ hour: 1 }], [{ year: 2020, nsec: 5 }], [{ zone: "Asia/Tokyo" }], [{ offset: 3600 }]] }
  own = ActiveSupport::IsolatedExecutionState[:time_zone]
  names = %w[year mon month day mday wday yday hour min sec usec nsec to_i tv_sec to_f to_date strftime to_s to_fs to_formatted_s rfc2822 rfc822 httpdate xmlschema iso8601 rfc3339
    past? future? today? tomorrow? yesterday? next_day? prev_day? between? before? after? change]
  classes = [*names, "-"].to_h { [_1, []] }
  check.observing do
    ["UTC", "Asia/Tokyo", "America/New_York"].each do |zone|
      Time.zone = zone
      times = [utc.in_time_zone, Time.current, Time.zone.at(0), Time.zone.local(2024, 3, 10, 2, 30), Time.zone.parse("2024-02-29 10:00"), Time.current + 1.month, Time.current - 1.day, Time.current + 1.day, Marshal.load(Marshal.dump(Time.current)),
        zoned.new(nil, Time.zone, DateTime.new(2024, 2, 29, 1, 2, 3))]
      dated = times.last
      # A difference that Ruby has no answer for raises, as a DateTime less a Time does.
      subtract = lambda do |time, other|
        classes["-"] |= [Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(time - other))]
      rescue TypeError
        nil
      end
      times.product([*times, utc, Time.now, 1.day, 1.month, 90.seconds, 5, 1.5, Rational(1, 3)]).each { |time, other| subtract.(time, other) }
      check.holds("a time in #{zone} less a duration or a number is a zoned time") { [1.day, 1.month, 5, 1.5].all? { zoned === times.first - _1 } }
      check.holds("two times that hold a DateTime differ by a Rational") { Rational === dated - dated }
      times.each do |time|
        check.holds("a time in #{zone} holds a Time, or the DateTime it was given") { [time.utc, time.time].all? { Time === _1 || time.equal?(times.last) } }
        names.each { |name| arguments.fetch(name, [[]]).each { |given| classes[name] |= [Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(time.public_send(name, *given)))] } }
      end
    end
  ensure
    ActiveSupport::IsolatedExecutionState[:time_zone] = own
  end
  check.saw(classes: classes.transform_values(&:sort))
end
