# frozen_string_literal: true

# The contract of the time in the app's zone: Time.zone gives a time zone
# and Time.current a time in it, where the app boots with a default zone.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; zone_times_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class ZoneTimes < Contract
    about "Time.zone gives an ActiveSupport::TimeZone and Time.current an ActiveSupport::TimeWithZone, where the app boots with a default time zone, " \
      "as do now, at, and local of a time zone. Its today and Date.current give a Date, with the days beside them."

    stands_on "activesupport",
      "lib/active_support/core_ext/time/zones.rb" => [
        "Time::<<self#zone: ::ActiveSupport::IsolatedExecutionState[:time_zone] || zone_default",
        "Time::<<self#zone=: ::ActiveSupport::IsolatedExecutionState[:time_zone] = find_zone!(time_zone)",
        "Time::<<self#find_zone!: return time_zone unless time_zone",
        "Time::<<self#find_zone!: ActiveSupport::TimeZone[time_zone] || raise(ArgumentError, \"Invalid Timezone: \#{time_zone}\")"
      ],
      "lib/active_support/core_ext/time/calculations.rb" => ["Time::<<self#current: ::Time.zone ? ::Time.zone.now : ::Time.now"],
      "lib/active_support/core_ext/date_and_time/zones.rb" => [
        "DateAndTime::Zones#in_time_zone: time_zone = ::Time.find_zone! zone",
        "DateAndTime::Zones#in_time_zone: time_with_zone(time, time_zone)",
        "DateAndTime::Zones#time_with_zone: ActiveSupport::TimeWithZone.new(time.utc? ? time : time.getutc, zone)"
      ],
      "lib/active_support/values/time_zone.rb" => [
        "ActiveSupport::TimeZone::<<self#[]: @lazy_zones_map[arg] ||= create(arg)",
        "ActiveSupport::TimeZone::<<self#[]: all.find { |z| z.utc_offset == arg.to_i }",
        "ActiveSupport::TimeZone::<<self#all: @zones ||= zones_map.values.sort",
        "ActiveSupport::TimeZone::<<self#clear: @zones = nil",
        "ActiveSupport::TimeZone#now: time_now.utc.in_time_zone(self)",
        "ActiveSupport::TimeZone#at: Time.at(*args).utc.in_time_zone(self)",
        "ActiveSupport::TimeZone#time_now: Time.now",
        "ActiveSupport::TimeZone#local: ActiveSupport::TimeWithZone.new(nil, self, time)",
        "ActiveSupport::TimeZone#today: tzinfo.now.to_date", "ActiveSupport::TimeZone#tomorrow: today + 1", "ActiveSupport::TimeZone#yesterday: today - 1"
      ],
      "lib/active_support/core_ext/date/calculations.rb" => ["Date::<<self#current: ::Time.zone ? ::Time.zone.today : ::Date.today",
        "Date::<<self#tomorrow: ::Date.current.tomorrow", "Date::<<self#yesterday: ::Date.current.yesterday",
        "Date#plus_with_duration: plus_without_duration(other)", "Date#minus_with_duration: minus_without_duration(other)", "Date#advance: d = d + options[:days] if options[:days]"],
      "lib/active_support/core_ext/date_time/calculations.rb" => ["DateTime::<<self#current: ::Time.zone ? ::Time.zone.now.to_datetime : ::Time.now.to_datetime"],
      "lib/active_support/time_with_zone.rb" => ["ActiveSupport::TimeWithZone#to_datetime: @to_datetime ||= utc.to_datetime.new_offset(Rational(utc_offset, 86_400))",
        "ActiveSupport::TimeWithZone#utc: @utc ||= incorporate_utc_offset(@time, -utc_offset)"],
      "lib/active_support/core_ext/date_and_time/calculations.rb" => ["DateAndTime::Calculations#tomorrow: advance(days: 1)", "DateAndTime::Calculations#yesterday: advance(days: -1)"]
    stands_on "tzinfo", "lib/tzinfo/timezone.rb" => ["TZInfo::Timezone#now: to_local(Time.now)", "TZInfo::Timezone#to_local: Timestamp.for(time) do |ts|"]
    at_run_time "the default time zone", guarded: "the booted app says whether Time.zone_default holds an ActiveSupport::TimeZone (the default_time_zone " \
      "gate, and the current_time gate for Time.current); where it holds none, as with config.time_zone set to nil, each reader keeps the skeleton's type. A call " \
      "of zone_default= in the checked code takes the types away"
    at_run_time "the zone of a request", free: "Time.zone= writes what find_zone! gives: a time zone, or the nil or the false it was handed, and Time.zone " \
      "then gives the default"
    at_run_time "the zones of ActiveSupport::TimeZone.all", guarded: "the readers depend on @zones; a visible change or escape of the shared array withholds them, and library values covers hidden writes"
    at_run_time "the writes of the zone", guarded: "the booted app gives no type where a text of the app names " \
      "ActiveSupport::IsolatedExecutionState (both gates), and a call of zone_default= in the checked code takes the types away"
    observed_by "zone_times_conformance"

    ZONE = "() -> ::ActiveSupport::TimeZone"
    TIME = "() -> ::ActiveSupport::TimeWithZone"
    # The three ways a zone is found, and what a time of it is made by.
    FOUND = ["Time::<<self#find_zone!", "ActiveSupport::TimeZone::<<self#[]"].freeze
    MADE = ["DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone", *FOUND].freeze
    NOW = ["ActiveSupport::TimeZone#now", "ActiveSupport::TimeZone#time_now", *MADE].freeze
    READ = ["Time::<<self#zone", "Time::<<self#zone=", "ActiveSupport::TimeZone::<<self#all", "ActiveSupport::TimeZone::<<self#clear"].freeze
    # zone_default is Ruby's own reader. The railtie writes it once at the
    # boot, which the gate reads.
    DEFAULT = "Time::<<self#zone_default"
    gives DEFAULT, ZONE, by: FOUND, reads: "@zone_default", writers: ["zone_default="], expands: "default_time_zone"
    gives "Time::<<self#zone", ZONE, by: [*READ, *FOUND], through: DEFAULT, variables: %w[@zones], expands: "default_time_zone"
    # Time.current names ::Time and reads no self, so a class below Time
    # changes nothing unless it answers the name itself.
    gives "Time::<<self#current", TIME, by: ["Time::<<self#current", *READ, *NOW], through: DEFAULT, variables: %w[@zones], expands: "current_time"
    # Time.zone gives whatever zone the request set, which may be an object
    # of a subclass of TimeZone or hold a method of its own, so the readers
    # of a zone hold only where the checked code can give none of these
    # names another body. Time.current reads through now, and falls with it.
    gives "ActiveSupport::TimeZone#now", TIME, by: NOW, closed: true, library_value: true,
      calls: ["ActiveSupport::TimeZone#time_now", "DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"]
    gives "ActiveSupport::TimeZone#at", "(*untyped) -> ::ActiveSupport::TimeWithZone", by: ["ActiveSupport::TimeZone#at", *MADE], closed: true, library_value: true,
      calls: ["DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"]

    gives "ActiveSupport::TimeZone#local", "(*untyped) -> ::ActiveSupport::TimeWithZone", by: "ActiveSupport::TimeZone#local", core: ["Time::<<self#utc"], makes: ["ActiveSupport::TimeWithZone"], closed: true, library_value: true

    # The day of a zone is Ruby's own Time#to_date of the time tzinfo gives,
    # which is a Time. One day more or less is a Date's own sum.
    SUMS = { core: ["Date#+", "Date#-"], core_as: { "Date#+" => "Date#plus_with_duration", "Date#-" => "Date#minus_with_duration" } }.freeze
    DAY = ["ActiveSupport::TimeZone#today", "TZInfo::Timezone#now", "TZInfo::Timezone#to_local"].freeze
    ADDED = ["Date#plus_with_duration", "Date#minus_with_duration"].freeze
    gives "ActiveSupport::TimeZone#today", "() -> ::Date", by: DAY, core: ["Time#to_date"], closed: true, library_value: true
    %w[tomorrow yesterday].each do |name|
      gives "ActiveSupport::TimeZone##{name}", "() -> ::Date", by: ["ActiveSupport::TimeZone##{name}", *DAY, *ADDED], calls: ["ActiveSupport::TimeZone#today"], core: ["Time#to_date", *SUMS.fetch(:core)],
        core_as: SUMS.fetch(:core_as), closed: true, library_value: true
      gives "Date::<<self##{name}", "() -> ::Date", by: ["Date::<<self##{name}", "Date::<<self#current", "DateAndTime::Calculations##{name}", "Date#advance", *DAY, *ADDED, *READ],
        core: ["Date::<<self#current", "Date##{name}", "Date#advance", "Time#to_date", *SUMS.fetch(:core)], core_as: { **SUMS.fetch(:core_as), "Date##{name}" => "DateAndTime::Calculations##{name}" },
        closed: true, variables: %w[@zones], library_value: true
    end
    gives "Date::<<self#current", "() -> ::Date", by: ["Date::<<self#current", *DAY, *READ], core: ["Date::<<self#today", "Time#to_date"], closed: true, variables: %w[@zones], library_value: true
    # A DateTime is a Date, and has a def of its own ahead of the one of Date:
    # with no type there, Date.current could have none either.
    gives "DateTime::<<self#current", "() -> ::DateTime", by: ["DateTime::<<self#current", "ActiveSupport::TimeWithZone#to_datetime", "ActiveSupport::TimeWithZone#utc", *NOW, *READ].uniq,
      calls: ["ActiveSupport::TimeWithZone#utc"], core: ["Time#to_datetime", "DateTime#new_offset"], makes: ["ActiveSupport::TimeWithZone"], variables: %w[@to_datetime @utc @zones], closed: true, library_value: true

    # The class each call of the conformance gave: with the default alone,
    # with a zone of the request's own, and after that zone was set to nil
    # and to false.
    ROWS = { "default" => "UTC", "own" => "Asia/Tokyo", "nil" => "UTC", "false" => "UTC" }.freeze
    SEEN = { zones: ROWS, classes: {
      "zone" => "ActiveSupport::TimeZone", "current" => "ActiveSupport::TimeWithZone", "now" => "ActiveSupport::TimeWithZone", "at" => "ActiveSupport::TimeWithZone", "local" => "ActiveSupport::TimeWithZone",
      "today" => "Date", "tomorrow" => "Date", "yesterday" => "Date", "Date.current" => "Date", "Date.tomorrow" => "Date", "Date.yesterday" => "Date", "DateTime.current" => "DateTime"
    } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads the zone each setting gives from its model of Time.zone.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("zones")
      settings = { "default" => "none", "own" => "(some (.zone \"Asia/Tokyo\"))", "nil" => "(some .nil)", "false" => "(some .false)" }
      rows = settings.map { |name, setting| lean.tuple(setting, lean.string(seen.fetch(name))) }
      lean.decide "agrees", "\"UTC\"", lean.list(rows), about: "Time.zone gave the request's own zone, and the default where it set none, nil, or false."
    end

    def self.examples(_probe, _report) = nil
  end
end
