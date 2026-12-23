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
      "as do now and at of a time zone."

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
        "ActiveSupport::TimeZone#now: time_now.utc.in_time_zone(self)",
        "ActiveSupport::TimeZone#at: Time.at(*args).utc.in_time_zone(self)",
        "ActiveSupport::TimeZone#time_now: Time.now"
      ]
    at_run_time "the default time zone", guarded: "the booted app says whether Time.zone_default holds an ActiveSupport::TimeZone (the default_time_zone " \
      "gate, and the current_time gate for Time.current); where it holds none, as with config.time_zone set to nil, each reader keeps the skeleton's type. A call " \
      "of zone_default= in the checked code takes the types away"
    at_run_time "the zone of a request", free: "Time.zone= writes what find_zone! gives: a time zone, or the nil or the false it was handed, and Time.zone " \
      "then gives the default"
    at_run_time "the zones of ActiveSupport::TimeZone.all", free: "each is made by create, which is new"
    at_run_time "the writes of the zone", guarded: "the booted app gives no type where a text of the app names " \
      "ActiveSupport::IsolatedExecutionState (both gates), and a call of zone_default= in the checked code takes the types away"
    observed_by "zone_times_conformance"

    ZONE = "() -> ::ActiveSupport::TimeZone"
    TIME = "() -> ::ActiveSupport::TimeWithZone"
    # The three ways a zone is found, and what a time of it is made by.
    FOUND = ["Time::<<self#find_zone!", "ActiveSupport::TimeZone::<<self#[]"].freeze
    MADE = ["DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone", *FOUND].freeze
    NOW = ["ActiveSupport::TimeZone#now", "ActiveSupport::TimeZone#time_now", *MADE].freeze
    READ = ["Time::<<self#zone", "Time::<<self#zone="].freeze
    # zone_default is Ruby's own reader. The railtie writes it once at the
    # boot, which the gate reads.
    DEFAULT = "Time::<<self#zone_default"
    gives DEFAULT, ZONE, by: FOUND, reads: "@zone_default", writers: ["zone_default="], expands: "default_time_zone"
    gives "Time::<<self#zone", ZONE, by: [*READ, *FOUND], through: DEFAULT, expands: "default_time_zone"
    # Time.current names ::Time and reads no self, so a class below Time
    # changes nothing unless it answers the name itself.
    gives "Time::<<self#current", TIME, by: ["Time::<<self#current", *READ, *NOW], through: DEFAULT, expands: "current_time"
    # Time.zone gives whatever zone the request set, which may be an object
    # of a subclass of TimeZone or hold a method of its own, so the readers
    # of a zone hold only where the checked code can give none of these
    # names another body. Time.current reads through now, and falls with it.
    gives "ActiveSupport::TimeZone#now", TIME, by: NOW, closed: true, library_value: true,
      calls: ["ActiveSupport::TimeZone#time_now", "DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"]
    gives "ActiveSupport::TimeZone#at", "(*untyped) -> ::ActiveSupport::TimeWithZone", by: ["ActiveSupport::TimeZone#at", *MADE], closed: true, library_value: true,
      calls: ["DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"]

    # The class each call of the conformance gave: with the default alone,
    # with a zone of the request's own, and after that zone was set to nil
    # and to false.
    ROWS = { "default" => "UTC", "own" => "Asia/Tokyo", "nil" => "UTC", "false" => "UTC" }.freeze
    SEEN = { zones: ROWS, classes: {
      "zone" => "ActiveSupport::TimeZone", "current" => "ActiveSupport::TimeWithZone", "now" => "ActiveSupport::TimeWithZone", "at" => "ActiveSupport::TimeWithZone"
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
