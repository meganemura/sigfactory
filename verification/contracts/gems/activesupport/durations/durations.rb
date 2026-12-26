# frozen_string_literal: true

# The contract of a length of time: 5.minutes gives an
# ActiveSupport::Duration, a sum of two gives one, and 5.minutes.ago gives a
# time in the app's zone.
# README.md beside this file says what it stands on and what it leaves out.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; durations_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class Durations < Contract
    about "a number gives an ActiveSupport::Duration for its units of time, + - * % on one give another, to_i gives an Integer, and ago, since, and their aliases " \
      "give an ActiveSupport::TimeWithZone where the app boots with a default time zone."

    DURATION = "ActiveSupport::Duration"
    MADE = "#{DURATION}::<<self"
    ZONED = "ActiveSupport::TimeWithZone"
    # The constructor that each unit calls. Two weeks make a fortnight.
    NUMERIC = %w[seconds minutes hours days weeks fortnights].to_h { [_1, _1 == "fortnights" ? "weeks" : _1] }.freeze
    INTEGER = %w[months years].to_h { [_1, _1] }.freeze

    stands_on "activesupport",
      "lib/active_support/core_ext/numeric/time.rb" => ["Numeric#seconds: ActiveSupport::Duration.seconds(self)",
        "Numeric#minutes: ActiveSupport::Duration.minutes(self)",
        "Numeric#hours: ActiveSupport::Duration.hours(self)",
        "Numeric#days: ActiveSupport::Duration.days(self)",
        "Numeric#weeks: ActiveSupport::Duration.weeks(self)",
        "Numeric#fortnights: ActiveSupport::Duration.weeks(self * 2)"],
      "lib/active_support/core_ext/integer/time.rb" => ["Integer#months: ActiveSupport::Duration.months(self)", "Integer#years: ActiveSupport::Duration.years(self)"],
      "lib/active_support/duration.rb" => [
        "ActiveSupport::Duration::<<self#seconds: new(value, { seconds: value }, false)", "ActiveSupport::Duration::<<self#minutes: new(value * SECONDS_PER_MINUTE, { minutes: value }, false)",
        "ActiveSupport::Duration::<<self#hours: new(value * SECONDS_PER_HOUR, { hours: value }, false)", "ActiveSupport::Duration::<<self#days: new(value * SECONDS_PER_DAY, { days: value }, true)",
        "ActiveSupport::Duration::<<self#weeks: new(value * SECONDS_PER_WEEK, { weeks: value }, true)", "ActiveSupport::Duration::<<self#months: new(value * SECONDS_PER_MONTH, { months: value }, true)",
        "ActiveSupport::Duration::<<self#years: new(value * SECONDS_PER_YEAR, { years: value }, true)", "ActiveSupport::Duration::<<self#build: new(value, parts, variable)",
        "ActiveSupport::Duration#+: Duration.new(value + other, @parts.merge(seconds: seconds), @variable)", "ActiveSupport::Duration#-: self + (-other)",
        "ActiveSupport::Duration#*: Duration.new(value * other, @parts.transform_values { |number| number * other }, @variable)", "ActiveSupport::Duration#%: Duration.build(value % other)",
        "ActiveSupport::Duration#-@: Duration.new(-value, @parts.transform_values(&:-@), @variable)", "ActiveSupport::Duration#raise_type_error: raise TypeError, \"no implicit conversion of \#{other.class} into \#{self.class}\"",
        "ActiveSupport::Duration#to_i: @value.to_i",
        "ActiveSupport::Duration#ago: sum(-1, time)", "ActiveSupport::Duration#since: sum(1, time)", "ActiveSupport::Duration#sum: t.since(sign * number * 3600)", "ActiveSupport::Duration#sum: t.advance(type => sign * number)",
        "ActiveSupport::Duration#method_missing: value.public_send(...)"
      ],
      "lib/active_support/time_with_zone.rb" => [
        "ActiveSupport::TimeWithZone#+: result.in_time_zone(time_zone)", "ActiveSupport::TimeWithZone#advance: utc.advance(options).in_time_zone(time_zone)",
        "ActiveSupport::TimeWithZone#method_missing: wrap_with_time_zone time.__send__(...)", "ActiveSupport::TimeWithZone#wrap_with_time_zone: self.class.new(nil, time_zone, time, periods.include?(period) ? period : nil)",
        "ActiveSupport::TimeWithZone#time: @time ||= incorporate_utc_offset(@utc, utc_offset)", "ActiveSupport::TimeWithZone#utc: @utc ||= incorporate_utc_offset(@time, -utc_offset)", "ActiveSupport::TimeWithZone#incorporate_utc_offset: time + offset"
      ],
      "lib/active_support/core_ext/time/calculations.rb" => [
        "Time::<<self#current: ::Time.zone ? ::Time.zone.now : ::Time.now", "Time#plus_with_duration: plus_without_duration(other)",
        "Time#advance: time_advanced_by_date.since(seconds_to_advance)", "Time#since: self + seconds"
      ],
      "lib/active_support/core_ext/time/zones.rb" => ["Time::<<self#zone: ::ActiveSupport::IsolatedExecutionState[:time_zone] || zone_default"],
      "lib/active_support/core_ext/date_and_time/zones.rb" => [
        "DateAndTime::Zones#in_time_zone: time_zone = ::Time.find_zone! zone", "DateAndTime::Zones#time_with_zone: ActiveSupport::TimeWithZone.new(time.utc? ? time : time.getutc, zone)"
      ],
      "lib/active_support/values/time_zone.rb" => ["ActiveSupport::TimeZone#now: time_now.utc.in_time_zone(self)", "ActiveSupport::TimeZone#time_now: Time.now"]

    at_run_time "the default time zone", guarded: "the booted app says whether Time.zone_default holds an ActiveSupport::TimeZone (the current_time gate, as for Time.current); " \
      "where it holds none, ago and since with no argument stay untyped"
    at_run_time "the number a Duration holds, and what it is added to or multiplied with", free: "each body ends in Duration.new or raises, and to_i of an Integer, a Float, a Rational, or a BigDecimal is an Integer"
    at_run_time "the time that ago or since is given", free: "a call with an argument is untyped"
    at_run_time "the public methods of Integer and Float", free: "the gem reads them in the booted app (the forwarded_number_methods expansion) and declares each untyped"
    observed_by "durations_conformance"

    # The aliases, by the def that each names.
    ALIASES = { "second" => "seconds", "minute" => "minutes", "hour" => "hours", "day" => "days", "week" => "weeks", "fortnight" => "fortnights", "month" => "months", "year" => "years",
      "from_now" => "since", "after" => "since", "until" => "ago", "before" => "ago" }.freeze

    def self.length(owner, name, made)
      [name, *ALIASES.filter_map { |other, of| other if of == name }].each do |each|
        gives "#{owner}##{each}", "() -> ::#{DURATION}", by: ["#{owner}##{name}", "#{MADE}##{made}"], core: ["#{MADE}##{made}"], makes: [DURATION],
          closed: true, library_value: true, **(each == name ? {} : { alias_of: name })
      end
    end

    NUMERIC.each { |name, made| length "Numeric", name, made }
    INTEGER.each { |name, made| length "Integer", name, made }

    # The other operand may be anything: the body makes a Duration of it, or
    # raises. `/` gives a number for another Duration, so it is left out.
    { "+" => [], "-" => ["+", "-@"], "*" => ["raise_type_error"], "%" => ["raise_type_error"], "-@" => [] }.each do |sign, more|
      also = more.map { "#{DURATION}##{_1}" }
      built = sign == "%" ? ["#{MADE}#build"] : []
      gives "#{DURATION}##{sign}", sign == "-@" ? "() -> ::#{DURATION}" : "(untyped) -> ::#{DURATION}", by: ["#{DURATION}##{sign}", *also, *built], calls: also, core: built, makes: [DURATION], closed: true, library_value: true
    end
    gives "#{DURATION}#to_i", "() -> ::Integer", by: "#{DURATION}#to_i", core: ["Integer#to_i", "Float#to_i"], closed: true, library_value: true

    # What Time.current gives is a zoned time, and each step of the sum gives
    # one for one.
    STEPS = ["#{ZONED}#+", "#{ZONED}#advance", "#{ZONED}#method_missing", "#{ZONED}#wrap_with_time_zone", "#{ZONED}#time", "#{ZONED}#utc", "#{ZONED}#incorporate_utc_offset",
      "Time#plus_with_duration", "Time#advance", "Time#since", "DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"].freeze
    NOW = ["Time::<<self#current", "Time::<<self#zone", "ActiveSupport::TimeZone#now", "ActiveSupport::TimeZone#time_now"].freeze
    %w[ago since].each do |name|
      [name, *ALIASES.filter_map { |other, of| other if of == name }].each do |each|
        gives "#{DURATION}##{each}", "() -> ::#{ZONED} | (untyped) -> untyped", by: ["#{DURATION}##{name}", "#{DURATION}#sum", *STEPS, *NOW],
          calls: ["#{DURATION}#sum", "#{ZONED}#advance", "#{ZONED}#wrap_with_time_zone"], core: ["Time::<<self#current", "#{ZONED}#since", "Time#+", "Time#in_time_zone", "Time#advance"],
          core_as: { "#{ZONED}#since" => "#{ZONED}#+", "Time#+" => "Time#plus_with_duration", "Time#in_time_zone" => "DateAndTime::Zones#in_time_zone" },
          through: "Time::<<self#zone_default", makes: [ZONED], expands: "current_time",
          closed: true, library_value: true, **(each == name ? {} : { alias_of: name })
      end
    end

    # A Duration has few methods of its own and sends every other name to
    # its number.
    answers "#{DURATION}#%{statement}", "(*untyped, **untyped) ?{ (*untyped, **untyped) -> untyped } -> untyped", by: "#{DURATION}#method_missing", answered_by: "#{DURATION}#method_missing",
      expands: "forwarded_number_methods"

    # The class each method gave in the conformance, for each number and each
    # other operand.
    CLASSES = gives.to_h { |row| [row.fetch(:method), [row.fetch(:type).split(" | ").first.split(" -> ").last.delete_prefix("::")]] }.freeze
    SEEN = { classes: CLASSES, forwarded: { "sent" => true, "complete" => true } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads the class of each value from its model of the bodies.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = seen.fetch("classes").map { |name, classes| lean.tuple(lean.string(name), lean.list(classes.map { lean.string(_1) })) }
      forwarded = seen.fetch("forwarded")
      lean.decide "agrees", lean.list(rows), (forwarded.fetch("sent") == true).to_s, (forwarded.fetch("complete") == true).to_s,
        about: "each method gave the class that its body gives, and a Duration sent every other name to its number."
    end

    def self.examples(_probe, _report) = nil
  end
end
