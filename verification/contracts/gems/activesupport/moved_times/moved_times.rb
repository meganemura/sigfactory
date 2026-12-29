# frozen_string_literal: true

# The contract of a time that is moved: a time in the app's zone with a
# length added to it, at the beginning of its month, or a week later is a
# time in that zone, and a Time or a Date moved by the calendar keeps its
# class. README.md beside this file says what it stands on and what it
# leaves out.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; moved_times_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class MovedTimes < Contract
    about "+, since, ago, and advance of an ActiveSupport::TimeWithZone give another, and so does each move by the calendar that it sends to its Time, as beginning_of_day and next_week. " \
      "The same moves of a Time give a Time, and those of a Date a Date."

    ZONED = "ActiveSupport::TimeWithZone"
    CALENDAR = "DateAndTime::Calculations"

    stands_on "activesupport",
      "lib/active_support/time_with_zone.rb" => [
        "ActiveSupport::TimeWithZone#+: result.in_time_zone(time_zone)", "ActiveSupport::TimeWithZone#ago: since(-other)", "ActiveSupport::TimeWithZone#in_time_zone: utc.in_time_zone(new_zone)",
        "ActiveSupport::TimeWithZone#advance: utc.advance(options).in_time_zone(time_zone)",
        "ActiveSupport::TimeWithZone#method_missing: wrap_with_time_zone time.__send__(...)",
        "ActiveSupport::TimeWithZone#wrap_with_time_zone: self.class.new(nil, time_zone, time, periods.include?(period) ? period : nil)",
        "ActiveSupport::TimeWithZone#time: @time ||= incorporate_utc_offset(@utc, utc_offset)", "ActiveSupport::TimeWithZone#utc: @utc ||= incorporate_utc_offset(@time, -utc_offset)",
        "ActiveSupport::TimeWithZone#incorporate_utc_offset: time + offset", "ActiveSupport::TimeWithZone#initialize: @time_zone, @time = time_zone, local_time",
        "ActiveSupport::TimeWithZone#initialize: @utc = transfer_time_values_to_utc_constructor(utc_time)",
        "ActiveSupport::TimeWithZone#get_period_and_ensure_valid_local_time: @time = transfer_time_values_to_utc_constructor(@time) unless @time.utc?",
        "ActiveSupport::TimeWithZone#transfer_time_values_to_utc_constructor: ::Time.utc(time.year, time.month, time.day, time.hour, time.min, time.sec + time.subsec)"
      ],
      "lib/active_support/core_ext/date_and_time/calculations.rb" => [
        "DateAndTime::Calculations#yesterday: advance(days: -1)",
        "DateAndTime::Calculations#tomorrow: advance(days: 1)",
        "DateAndTime::Calculations#on_weekend?: WEEKEND_DAYS.include?(wday)",
        "DateAndTime::Calculations#on_weekday?: !WEEKEND_DAYS.include?(wday)",
        "DateAndTime::Calculations#days_ago: advance(days: -days)",
        "DateAndTime::Calculations#days_since: advance(days: days)",
        "DateAndTime::Calculations#weeks_ago: advance(weeks: -weeks)",
        "DateAndTime::Calculations#weeks_since: advance(weeks: weeks)",
        "DateAndTime::Calculations#months_ago: advance(months: -months)",
        "DateAndTime::Calculations#months_since: advance(months: months)",
        "DateAndTime::Calculations#years_ago: advance(years: -years)",
        "DateAndTime::Calculations#years_since: advance(years: years)",
        "DateAndTime::Calculations#beginning_of_month: first_hour(change(day: 1))",
        "DateAndTime::Calculations#beginning_of_quarter: beginning_of_month.change(month: first_quarter_month)",
        "DateAndTime::Calculations#end_of_quarter: beginning_of_month.change(month: last_quarter_month).end_of_month",
        "DateAndTime::Calculations#quarter: (month / 3.0).ceil",
        "DateAndTime::Calculations#beginning_of_year: change(month: 1).beginning_of_month",
        "DateAndTime::Calculations#next_week: same_time ? copy_time_to(result) : result",
        "DateAndTime::Calculations#next_weekday: next_week(:monday, same_time: true)",
        "DateAndTime::Calculations#next_quarter: months_since(3)",
        "DateAndTime::Calculations#prev_week: same_time ? copy_time_to(result) : result",
        "DateAndTime::Calculations#prev_weekday: copy_time_to(beginning_of_week(:friday))",
        "DateAndTime::Calculations#last_month: months_ago(1)",
        "DateAndTime::Calculations#prev_quarter: months_ago(3)",
        "DateAndTime::Calculations#last_year: years_ago(1)",
        "DateAndTime::Calculations#days_to_week_start: (wday - start_day_number) % 7",
        "DateAndTime::Calculations#beginning_of_week: acts_like?(:time) ? result.midnight : result",
        "DateAndTime::Calculations#monday: beginning_of_week(:monday)",
        "DateAndTime::Calculations#end_of_week: last_hour(days_since(6 - days_to_week_start(start_day)))",
        "DateAndTime::Calculations#sunday: end_of_week(:monday)",
        "DateAndTime::Calculations#end_of_month: last_hour(days_since(last_day - day))",
        "DateAndTime::Calculations#end_of_year: change(month: 12).end_of_month",
        "DateAndTime::Calculations#all_day: beginning_of_day..end_of_day",
        "DateAndTime::Calculations#all_week: beginning_of_week(start_day)..end_of_week(start_day)",
        "DateAndTime::Calculations#all_month: beginning_of_month..end_of_month",
        "DateAndTime::Calculations#all_quarter: beginning_of_quarter..end_of_quarter",
        "DateAndTime::Calculations#all_year: beginning_of_year..end_of_year",
        "DateAndTime::Calculations#next_occurring: advance(days: from_now)",
        "DateAndTime::Calculations#prev_occurring: advance(days: -ago)",
        "DateAndTime::Calculations#first_hour: date_or_time.acts_like?(:time) ? date_or_time.beginning_of_day : date_or_time",
        "DateAndTime::Calculations#last_hour: date_or_time.acts_like?(:time) ? date_or_time.end_of_day : date_or_time",
        "DateAndTime::Calculations#days_span: (DAYS_INTO_WEEK.fetch(day) - DAYS_INTO_WEEK.fetch(Date.beginning_of_week)) % 7",
        "DateAndTime::Calculations#copy_time_to: other.change(hour: hour, min: min, sec: sec, nsec: try(:nsec))"
      ],
      "lib/active_support/core_ext/time/calculations.rb" => [
        "Time#change: ::Time.new(new_year, new_month, new_day, new_hour, new_min, new_sec, utc_offset)",
        "Time#advance: time_advanced_by_date.since(seconds_to_advance)",
        "Time#ago: since(-seconds)",
        "Time#since: self + seconds",
        "Time#beginning_of_day: change(hour: 0)",
        "Time#middle_of_day: change(hour: 12)",
        "Time#end_of_day: usec: Rational(999999999, 1000)",
        "Time#beginning_of_hour: change(min: 0)",
        "Time#end_of_hour: usec: Rational(999999999, 1000)",
        "Time#beginning_of_minute: change(sec: 0)",
        "Time#end_of_minute: usec: Rational(999999999, 1000)",
        "Time#plus_with_duration: plus_without_duration(other)",
        "Time#prev_day: advance(days: -days)",
        "Time#next_day: advance(days: days)",
        "Time#prev_month: advance(months: -months)",
        "Time#next_month: advance(months: months)",
        "Time#prev_year: advance(years: -years)",
        "Time#next_year: advance(years: years)",
        "Time#seconds_since_midnight: to_i - change(hour: 0).to_i + (usec / 1.0e+6)",
        "Time#seconds_until_end_of_day: end_of_day.to_i - to_i"
      ],
      "lib/active_support/core_ext/date/calculations.rb" => [
        "Date#advance: d = d + options[:days] if options[:days]",
        "Date#change: options.fetch(:day, day)",
        "Date#plus_with_duration: plus_without_duration(other)",
        "Date#beginning_of_day: in_time_zone",
        "Date#end_of_day: in_time_zone.end_of_day"
      ],
      "lib/active_support/core_ext/date_time/calculations.rb" => [
        "DateTime#advance: datetime_advanced_by_date.since(seconds_to_advance)",
        "DateTime#change: options.fetch(:start, start)",
        "DateTime#since: self + Rational(seconds, 86400)",
        "DateTime#beginning_of_day: change(hour: 0)",
        "DateTime#end_of_day: change(hour: 23, min: 59, sec: 59, usec: Rational(999999999, 1000))"
      ],
      "lib/active_support/core_ext/date_and_time/zones.rb" => [
        "DateAndTime::Zones#in_time_zone: time_zone = ::Time.find_zone! zone", "DateAndTime::Zones#time_with_zone: ActiveSupport::TimeWithZone.new(time.utc? ? time : time.getutc, zone)",
        "DateAndTime::Zones#time_with_zone: ActiveSupport::TimeWithZone.new(nil, zone, to_time(:utc))"
      ],
      "lib/active_support/core_ext/time/zones.rb" => [
        "Time::<<self#zone: ::ActiveSupport::IsolatedExecutionState[:time_zone] || zone_default", "Time::<<self#zone=: ::ActiveSupport::IsolatedExecutionState[:time_zone] = find_zone!(time_zone)",
        "Time::<<self#find_zone!: ActiveSupport::TimeZone[time_zone] || raise(ArgumentError, \"Invalid Timezone: \#{time_zone}\")"
      ],
      "lib/active_support/values/time_zone.rb" => ["ActiveSupport::TimeZone::<<self#[]: @lazy_zones_map[arg] ||= create(arg)"],
      "lib/active_support/duration.rb" => ["ActiveSupport::Duration#since: sum(1, time)", "ActiveSupport::Duration#sum: t.since(sign * number * 3600)", "ActiveSupport::Duration#sum: t.advance(type => sign * number)"]

    at_run_time "the time that the object holds", guarded: "a zoned time holds a Time, or the DateTime it was made with, and either acts like a time, so each move is wrapped in the zone again. " \
      "The texts of the app are read on each run for a write of @time or @utc on such an object (variables:)"
    at_run_time "the zone that the object holds", assumed: "every ActiveSupport::TimeWithZone used for a move holds a time zone. A supplied period can make a zoneless value readable even though adding seconds gives a plain Time"
    at_run_time "what a time is moved by", free: "Ruby's own Time#+ gives a Time or raises, and each other move ends in change or since of the time itself. A Date adds a count of days with Ruby's own +, " \
      "but a Duration of hours makes a time of it, so the moves that take a count have their type for an Integer alone"
    at_run_time "Date.beginning_of_week", free: "any day of the week gives the same class, and another value raises"
    at_run_time "a class below ActiveSupport::TimeWithZone, Time, or Date", guarded: "the booted app and its texts say whether there is one, and that one below Time or Date answers no move itself (the zoned_times gate). Each move of such a class gives a Time or a Date, whatever class it was asked of"
    at_run_time "the methods of Time, Date, and DateTime that the bodies call", guarded: "the booted app says that Ruby or a def the contract read answers each (core:), and the texts of the app are read on each run"
    observed_by "moved_times_conformance"

    # What each body calls on self, or on a time that it moved, by name.
    # beginning_of_day and end_of_day stand for what acts like a time.
    STEPS = {
      "yesterday" => %w[advance], "tomorrow" => %w[advance],
      **%w[days weeks months years].flat_map { |unit| ["#{unit}_ago", "#{unit}_since"] }.to_h { [_1, %w[advance]] },
      "first_hour" => %w[acts_like? beginning_of_day], "last_hour" => %w[acts_like? end_of_day], "days_span" => [], "copy_time_to" => %w[change],
      "days_to_week_start" => %w[wday], "beginning_of_month" => %w[first_hour change], "beginning_of_quarter" => %w[beginning_of_month change], "end_of_quarter" => %w[beginning_of_month change end_of_month],
      "beginning_of_year" => %w[change beginning_of_month], "end_of_year" => %w[change end_of_month], "beginning_of_week" => %w[days_ago days_to_week_start acts_like? midnight],
      "end_of_week" => %w[last_hour days_since days_to_week_start], "monday" => %w[beginning_of_week], "sunday" => %w[end_of_week], "end_of_month" => %w[last_hour days_since],
      "next_week" => %w[first_hour weeks_since beginning_of_week days_since days_span copy_time_to], "prev_week" => %w[first_hour weeks_ago beginning_of_week days_since days_span copy_time_to],
      "next_weekday" => %w[next_day on_weekend? next_week], "prev_weekday" => %w[prev_day on_weekend? copy_time_to beginning_of_week], "on_weekend?" => %w[wday], "on_weekday?" => %w[wday],
      "next_quarter" => %w[months_since], "prev_quarter" => %w[months_ago], "last_month" => %w[months_ago], "last_year" => %w[years_ago], "quarter" => %w[month],
      "next_occurring" => %w[advance wday], "prev_occurring" => %w[advance wday], "all_day" => %w[beginning_of_day end_of_day], "all_week" => %w[beginning_of_week end_of_week],
      "all_month" => %w[beginning_of_month end_of_month], "all_quarter" => %w[beginning_of_quarter end_of_quarter], "all_year" => %w[beginning_of_year end_of_year]
    }.freeze
    # The names that a class body gives another method, by class.
    ALIASES = { "last_week" => "prev_week", "last_weekday" => "prev_weekday", "last_quarter" => "prev_quarter",
      **%w[beginning_of_month beginning_of_quarter end_of_quarter beginning_of_year beginning_of_week end_of_week end_of_month end_of_year].to_h { ["at_#{_1}", _1] } }.freeze
    HOURS = { "midnight" => "beginning_of_day", "at_midnight" => "beginning_of_day", "at_beginning_of_day" => "beginning_of_day", "midday" => "middle_of_day", "noon" => "middle_of_day",
      "at_midday" => "middle_of_day", "at_noon" => "middle_of_day", "at_middle_of_day" => "middle_of_day", "at_end_of_day" => "end_of_day", "at_beginning_of_hour" => "beginning_of_hour",
      "at_end_of_hour" => "end_of_hour", "at_beginning_of_minute" => "beginning_of_minute", "at_end_of_minute" => "end_of_minute", "in" => "since" }.freeze

    # Every method that the body of name reaches through STEPS, name first.
    def self.reached(name)
      found = [name]
      found.each { found.concat(STEPS.fetch(_1, []) - found) }
      found
    end

    # What a move of a Time runs, and what puts a time in the zone again.
    MOVED = %w[Time#change Time#advance Time#since Time#plus_with_duration Date#advance Date#plus_with_duration ActiveSupport::Duration#since ActiveSupport::Duration#sum].freeze
    # The defs that answer one of these under another name.
    CORE_AS = { "Time#+" => "Time#plus_with_duration", "Date#+" => "Date#plus_with_duration", "Time#in_time_zone" => "DateAndTime::Zones#in_time_zone",
      "Date#in_time_zone" => "DateAndTime::Zones#in_time_zone" }.freeze

    # What makes the time or the date that change gives.
    NEW = %w[Time::<<self#new Time::<<self#utc Time::<<self#local].freeze
    NEW_DATE = %w[Date::<<self#new DateTime::<<self#civil].freeze

    # A method of Time's own.
    TIMED = { "change" => "(untyped)", "advance" => "(untyped)", "since" => "(untyped)", "ago" => "(untyped)",
      **%w[beginning_of_day middle_of_day end_of_day beginning_of_hour end_of_hour beginning_of_minute end_of_minute].to_h { [_1, "()"] },
      **%w[day month year].flat_map { |unit| ["prev_#{unit}", "next_#{unit}"] }.to_h { [_1, "(?untyped)"] } }.freeze
    TIMED.each do |name, takes|
      [name, *HOURS.filter_map { |other, of| other if of == name }].each do |each|
        gives "Time##{each}", "#{takes} -> ::Time", by: ["Time##{name}", *MOVED].uniq, core: [*%w[Time#+ Time#change Time#advance Time#since Time#to_date Date#advance Date#+], *NEW],
          core_as: CORE_AS.slice("Time#+", "Date#+"), expands: "zoned_times", closed: true, library_value: true, **(each == name ? {} : { alias_of: name })
      end
    end
    gives "Time#seconds_since_midnight", "() -> ::Float", by: %w[Time#seconds_since_midnight Time#change], core: [*%w[Time#change Time#to_i Time#usec], *NEW], expands: "zoned_times", closed: true, library_value: true
    gives "Time#seconds_until_end_of_day", "() -> ::Integer", by: %w[Time#seconds_until_end_of_day Time#end_of_day Time#change], core: [*%w[Time#change Time#end_of_day Time#to_i], *NEW], expands: "zoned_times", closed: true, library_value: true

    # A method of the module that Time and Date mix in, DateTime with it. Each
    # class has its own change and advance, and its own beginning_of_day
    # and end_of_day, which only what acts like a time is asked for. The type
    # is written on Time and on Date, since a class below one of them, as
    # Zip::DOSTime, may give a plain one.
    CLASSES_OF = %w[Time Date DateTime].freeze
    GIVEN = %w[Time Date].freeze
    OWN = %w[change advance beginning_of_day end_of_day].freeze
    COUNT = "(bot) -> untyped | (::Integer) -> self | (untyped) -> untyped"
    def self.type(name)
      case name
      when /_(?:ago|since)\z/ then COUNT
      when "all_day" then "() -> ::Range[untyped]"
      when "all_week" then "(?untyped) -> ::Range[self]"
      when /\Aall_/ then "() -> ::Range[self]"
      when /\Aon_/ then "() -> bool"
      when "quarter" then "() -> ::Integer"
      when "next_week", "prev_week" then "(?untyped, ?same_time: untyped) -> self"
      when "beginning_of_week", "end_of_week" then "(?untyped) -> self"
      when "next_occurring", "prev_occurring" then "(untyped) -> self"
      else "() -> self"
      end
    end
    ZONES = ["DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"].freeze
    CALENDARS = (STEPS.keys - %w[first_hour last_hour days_span copy_time_to days_to_week_start]).freeze
    CALENDARS.each do |name|
      reached = reached(name)
      steps = reached & STEPS.keys
      owned = reached & OWN
      owned |= ["beginning_of_day"] if reached.include?("midnight")
      bodies = steps.map { "#{CALENDAR}##{_1}" }
      # The day of a Date begins at a time in the zone.
      zoned = owned.intersect?(%w[beginning_of_day end_of_day]) ? ["Date#in_time_zone"] : []
      by = [*bodies, *(zoned.any? ? ZONES : []), *CLASSES_OF.product(owned).map { |on, each| "#{on}##{each}" }, *MOVED, "DateTime#change", "DateTime#advance", "DateTime#since"].uniq
      calls = reached - ["acts_like?"] - [name]
      core = CLASSES_OF.product(calls).filter_map { |on, each| "#{on}##{each}" unless on == "Date" && each == "midnight" }
      core_as = core.filter_map do |call|
        on, each = call.split("#")
        if steps.include?(each) then [call, "#{CALENDAR}##{each}"]
        elsif each == "midnight" then [call, "#{on}#beginning_of_day"]
        end
      end.to_h
      GIVEN.product([name, *ALIASES.filter_map { |other, of| other if of == name }]).each do |on, each|
        gives "#{on}##{each}", type(name).gsub(/\bself\b/, "::#{on}"), answered_by: CALENDAR, expands: "zoned_times", by:, core: [*core, "Time#+", "Date#+", *zoned, *NEW, *NEW_DATE].uniq, core_as: core_as.merge(CORE_AS.slice("Time#+", "Date#+", *zoned)), closed: true, library_value: true,
          **(each == name ? {} : { alias_of: name })
      end
    end

    # The sums of a zoned time, which its own defs write.
    # What puts a Time in the object, and what gives it and wraps the next one.
    MADE = %w[initialize get_period_and_ensure_valid_local_time transfer_time_values_to_utc_constructor].map { "#{ZONED}##{_1}" }.freeze
    HELD = %w[time utc incorporate_utc_offset method_missing wrap_with_time_zone].map { "#{ZONED}##{_1}" }.freeze
    SUMS = { "+" => "(untyped)", "ago" => "(untyped)", "advance" => "(untyped)" }.freeze
    SUMS.each do |name, takes|
      [name, *(name == "+" ? %w[since in] : [])].each do |each|
        gives "#{ZONED}##{each}", "#{takes} -> ::#{ZONED}", by: [*["#{ZONED}##{name}", ("#{ZONED}#+" if name == "ago")].compact, *MADE, *HELD, *MOVED, *ZONES],
          calls: [*HELD, *MADE.drop(1)], core: ["#{ZONED}#since", "Time::<<self#utc", "Time#+", "Time#in_time_zone", "Time#advance", "Time#since", "Time#change", *NEW].uniq.drop(name == "ago" ? 0 : 1),
          core_as: { **(name == "ago" ? { "#{ZONED}#since" => "#{ZONED}#+" } : {}), **CORE_AS.slice("Time#+", "Time#in_time_zone") }, makes: [ZONED], variables: %w[@time @utc @time_zone],
          closed: true, library_value: true, expands: "zoned_times", **(each == name ? {} : { alias_of: name })
      end
    end

    # A time or a date put in a zone. The zone is the one named, or the one
    # that Time.zone gives where the app boots with a default. Any other
    # argument may be nil, which gives a plain time.
    FOUND = ["Time::<<self#find_zone!", "ActiveSupport::TimeZone::<<self#[]", "Time::<<self#zone", "Time::<<self#zone="].freeze
    PUT = "(bot) -> untyped | (?(::ActiveSupport::TimeZone | ::String)) -> ::#{ZONED} | (untyped) -> untyped"
    gives ZONES.first, PUT, by: [*ZONES, *FOUND], calls: ZONES.drop(1), core: ["Time::<<self#find_zone!", "Time::<<self#zone"], through: "Time::<<self#zone_default", makes: [ZONED],
      expands: "default_time_zone", closed: true, library_value: true
    gives "#{ZONED}#in_time_zone", PUT, by: ["#{ZONED}#in_time_zone", *HELD, *MADE, *ZONES, *FOUND].uniq, calls: [*HELD, *MADE.drop(1)],
      core: ["Time::<<self#find_zone!", "Time::<<self#zone", "Time#in_time_zone", "Time#+"], core_as: CORE_AS.slice("Time#in_time_zone"), through: "Time::<<self#zone_default", makes: [ZONED], variables: %w[@time @utc @time_zone],
      expands: "default_time_zone", closed: true, library_value: true

    # The moves that a zoned time sends to its Time in method_missing. It
    # puts a time in the zone again, and each end of a range of times.
    WRAPPED = ["#{ZONED}#method_missing", "#{ZONED}#wrap_with_time_zone", "#{ZONED}#time", "#{ZONED}#incorporate_utc_offset"].freeze
    def self.sent(type)
      type.sub(type("days_ago").gsub(/\bself\b/, "::Time"), "(untyped) -> ::Time").sub("::Range[untyped]", "::Range[::Time]").sub(/(?<=[\[ ])::Time(?=\]|\z)/, "::#{ZONED}")
    end
    gives.map { [_1.fetch(:method), _1.fetch(:type)] }.each do |method, type|
      owner, name = method.split("#")
      next if owner != "Time" || %w[change advance since in ago seconds_since_midnight].include?(name)

      answers "#{ZONED}##{name}", sent(type), by: WRAPPED, answered_by: WRAPPED.first, where_typed: method
    end

    # The classes that the conformance must see, by the receiver's: for a
    # range, the class of its ends beside it.
    def self.seen(type, receiver)
      case type.split(/ \| (?=\()/).then { |ways| ways.fetch(1, type) }.split(" -> ").last
      when /\A::Range\[::(?:Time|Date)\]\z/ then ["Range of #{receiver}"]
      when "::Range[untyped]" then [receiver == "Date" ? "Range of #{ZONED}" : "Range of #{receiver}"]
      when "::Time", "::Date" then [receiver]
      when "bool" then %w[FalseClass TrueClass]
      when "::Range[::#{ZONED}]" then ["Range of #{ZONED}"]
      when "::#{ZONED}" then [ZONED]
      else [type.split(" -> ").last.delete_prefix("::")]
      end
    end
    CLASSES = [*gives, *answers].flat_map do |row|
      owner, name = row.fetch(:method).split("#")
      # A DateTime is a Date, and its moves give a DateTime.
      { "DateAndTime::Zones" => CLASSES_OF, "Date" => %w[Date DateTime] }.fetch(owner, [owner]).map { |on| ["#{on}##{name}", seen(row.fetch(:type), on)] }
    end.sort.to_h.freeze
    SEEN = { classes: CLASSES }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads the class of each value from its model of the bodies.
    def self.certify(lean, report, _signatures)
      # One row holds the methods of a class that gave the same classes.
      alike = report.fetch("observations").fetch("classes").group_by { |method, classes| [method.split("#").first, classes] }
      rows = alike.map do |(on, classes), methods|
        lean.tuple(lean.string(on), lean.list(methods.map { |method, _| lean.string(method.split("#").last) }), lean.list(classes.map { lean.string(_1) }))
      end
      lean.decide "agrees", lean.list(rows), about: "each move gave the class that its body gives."
    end

    def self.examples(_probe, _report) = nil
  end
end
