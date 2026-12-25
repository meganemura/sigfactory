# frozen_string_literal: true

# The contract of what a time in the app's zone gives: created_at.year an
# Integer, created_at.strftime("%F") a String, expires_at.past? a bool.
# README.md beside this file says what it stands on and what it leaves out.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; zoned_reads_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class ZonedReads < Contract
    about "the readers, formats, and questions of an ActiveSupport::TimeWithZone give the class that the Time it holds gives: an Integer, a Float, a Date, a String, or a bool. " \
      "The difference of two times is a number, and change gives a time in the zone, as does a time less a length."

    ZONED = "ActiveSupport::TimeWithZone"
    # The readers that one loop defines in a version of the gem, and that
    # another version writes out as defs.
    PARTS = %w[year mon month day mday wday yday hour min sec usec nsec].freeze
    LOOPED = [*PARTS, "to_date"].freeze
    LOOP = <<~'RUBY'.chomp.gsub(/^(?=.)/, "    ").lstrip.freeze
      %w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|
        class_eval <<-EOV, __FILE__, __LINE__ + 1
          def #{method_name}    # def month
            time.#{method_name} #   time.month
          end                   # end
        EOV
      end
    RUBY

    stands_on "activesupport",
      "lib/active_support/time_with_zone.rb" => [
        "ActiveSupport::TimeWithZone#initialize: @time_zone, @time = time_zone, local_time",
        "ActiveSupport::TimeWithZone#initialize: @utc = transfer_time_values_to_utc_constructor(utc_time)",
        "ActiveSupport::TimeWithZone#initialize: @period = get_period_and_ensure_valid_local_time(period)",
        "ActiveSupport::TimeWithZone#time: @time ||= incorporate_utc_offset(@utc, utc_offset)",
        "ActiveSupport::TimeWithZone#utc: @utc ||= incorporate_utc_offset(@time, -utc_offset)",
        "ActiveSupport::TimeWithZone#incorporate_utc_offset: time + offset",
        "ActiveSupport::TimeWithZone#get_period_and_ensure_valid_local_time: @time = transfer_time_values_to_utc_constructor(@time) unless @time.utc?",
        "ActiveSupport::TimeWithZone#transfer_time_values_to_utc_constructor: ::Time.utc(time.year, time.month, time.day, time.hour, time.min, time.sec + time.subsec)",
        # A version writes the readers out; another makes them in a loop.
        ["ActiveSupport::TimeWithZone#year: time.year", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#mon: time.mon", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#month: time.month", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#day: time.day", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#mday: time.mday", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#wday: time.wday", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#yday: time.yday", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#hour: time.hour", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#min: time.min", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#sec: time.sec", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#usec: time.usec", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#nsec: time.nsec", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        ["ActiveSupport::TimeWithZone#to_date: time.to_date", "%w(year mon month day mday wday yday hour min sec usec nsec to_date).each do |method_name|"],
        "ActiveSupport::TimeWithZone#to_i: utc.to_i",
        "ActiveSupport::TimeWithZone#to_f: utc.to_f",
        "ActiveSupport::TimeWithZone#localtime: utc.getlocal(utc_offset)",
        "ActiveSupport::TimeWithZone#strftime: getlocal(utc_offset).strftime(format)",
        "ActiveSupport::TimeWithZone#to_fs: formatter.respond_to?(:call) ? formatter.call(self).to_s : strftime(formatter)",
        "ActiveSupport::TimeWithZone#to_fs: to_s",
        [["ActiveSupport::TimeWithZone#to_s: transfer_time_values_to_utc_constructor(utc).to_s"],
          ["ActiveSupport::TimeWithZone#to_s: \"\#{time.strftime(\"%Y-%m-%d %H:%M:%S\")} \#{formatted_offset(false, 'UTC')}\" # mimicking Ruby Time#to_s format"]],
        "ActiveSupport::TimeWithZone#rfc2822: to_fs(:rfc822)",
        "ActiveSupport::TimeWithZone#httpdate: utc.httpdate",
        ["ActiveSupport::TimeWithZone#xmlschema: utc.iso8601(precision)",
         "ActiveSupport::TimeWithZone#xmlschema: \"\#{time.strftime(PRECISIONS[fraction_digits.to_i])}\#{formatted_offset(true, 'Z')}\""],
        "ActiveSupport::TimeWithZone#past?: utc.past?",
        "ActiveSupport::TimeWithZone#future?: utc.future?",
        "ActiveSupport::TimeWithZone#today?: time.today?",
        "ActiveSupport::TimeWithZone#tomorrow?: time.tomorrow?",
        "ActiveSupport::TimeWithZone#yesterday?: time.yesterday?",
        "ActiveSupport::TimeWithZone#between?: utc.between?(min, max)",
        "ActiveSupport::TimeWithZone#-: getutc - other.getutc",
        "ActiveSupport::TimeWithZone#-: result.in_time_zone(time_zone)",
        "ActiveSupport::TimeWithZone#method_missing: wrap_with_time_zone time.__send__(...)",
        "ActiveSupport::TimeWithZone#wrap_with_time_zone: self.class.new(nil, time_zone, time, periods.include?(period) ? period : nil)",
        "ActiveSupport::TimeWithZone#change: self.class.new(nil, new_zone, new_time, periods.include?(period) ? period : nil)"
      ],
      "lib/active_support/core_ext/time/calculations.rb" => [
        "Time#change: ::Time.new(new_year, new_month, new_day, new_hour, new_min, new_sec, utc_offset)",
        "Time#plus_with_duration: plus_without_duration(other)", "Time#advance: time_advanced_by_date.since(seconds_to_advance)",
        "Time#since: self + seconds", "Time#minus_with_duration: minus_without_duration(other)", "Time#minus_with_coercion: other = other.comparable_time if other.respond_to?(:comparable_time)"
      ],
      "lib/active_support/core_ext/time/conversions.rb" => ["Time#to_fs: formatter.respond_to?(:call) ? formatter.call(self).to_s : strftime(formatter)"],
      "lib/active_support/core_ext/date_and_time/calculations.rb" => [
        "DateAndTime::Calculations#past?: self < self.class.current", "DateAndTime::Calculations#future?: self > self.class.current",
        "DateAndTime::Calculations#today?: to_date == ::Date.current", "DateAndTime::Calculations#tomorrow?: to_date == ::Date.current.tomorrow",
        "DateAndTime::Calculations#yesterday?: to_date == ::Date.current.yesterday"
      ],
      "lib/active_support/core_ext/date_and_time/zones.rb" => [
        "DateAndTime::Zones#in_time_zone: time_zone = ::Time.find_zone! zone", "DateAndTime::Zones#time_with_zone: ActiveSupport::TimeWithZone.new(time.utc? ? time : time.getutc, zone)"
      ],
      "lib/active_support/duration.rb" => ["ActiveSupport::Duration#since: sum(1, time)", "ActiveSupport::Duration#ago: sum(-1, time)", "ActiveSupport::Duration#sum: t.since(sign * number * 3600)"]
    at_run_time "the time that the object holds", guarded: "initialize, time, and utc put a Time in both variables, made with Time.utc or by adding an offset to " \
      "one, whatever time they are given. An object given a DateTime in UTC as its local time holds that DateTime, and each method here gives the same class for it. " \
      "The texts of the app are read on each run for a write of @time or @utc on such an object (variables:)"
    at_run_time "the formats of Time::DATE_FORMATS", free: "to_fs hands a text to strftime and calls to_s on what any other format gives, which is a String either way"
    at_run_time "a class below ActiveSupport::TimeWithZone", guarded: "the booted app and its texts say whether there is one (the zoned_times gate), since it may put another value in the two variables"
    at_run_time "the methods of Time and Date that the bodies call", guarded: "the booted app says that Ruby or a def the contract read answers each (core:), and the texts of the app are read on each run"
    observed_by "zoned_reads_conformance"

    def self.defs(*names) = names.map { "#{ZONED}##{_1}" }

    # What puts a Time in the object, and what gives it.
    CALLED = defs("time", "utc", "incorporate_utc_offset", "get_period_and_ensure_valid_local_time", "transfer_time_values_to_utc_constructor").freeze
    # A local time in the hour that a zone skips is moved on by a Duration.
    MOVED = ["Time#plus_with_duration", "ActiveSupport::Duration#since", "ActiveSupport::Duration#sum", "Time#advance", "Time#since"].freeze
    HELD = [*defs("initialize"), *CALLED, *MOVED].freeze
    CORE = ["Time::<<self#utc", "Time#+"].freeze
    # The defs that answer one of these under another name.
    CORE_AS = { "Time#+" => "Time#plus_with_duration", "#{ZONED}#getlocal" => "#{ZONED}#localtime",
      "Time#-" => "Time#minus_with_coercion", "#{ZONED}#getutc" => "#{ZONED}#utc" }.freeze
    VARIABLES = %w[@time @utc].freeze

    def self.reads(name, type, by: [], calls: [], core: [], **more)
      core = [*core, *CORE].uniq
      gives "#{ZONED}##{name}", type, by: [*defs(more[:alias_of] || name), *by, *HELD].uniq, calls: [*calls, *CALLED].uniq, core:, core_as: CORE_AS.slice(*core),
        variables: VARIABLES, closed: true, library_value: true, expands: "zoned_times", **more
    end

    LOOPED.each { |name| reads name, "() -> ::#{name == "to_date" ? "Date" : "Integer"}", core: ["Time##{name}"], defined_by: LOOP, shape: "()" }
    reads "to_i", "() -> ::Integer", core: ["Time#to_i"]
    reads "tv_sec", "() -> ::Integer", core: ["Time#to_i"], alias_of: "to_i"
    reads "to_f", "() -> ::Float", core: ["Time#to_f"]

    # What strftime calls, what to_s calls beside it, and what to_fs does.
    FORMATTED = { by: defs("localtime"), core: ["#{ZONED}#getlocal", "Time#getlocal", "Time#strftime"] }.freeze
    PRINTED = { by: FORMATTED[:by], core: [*FORMATTED[:core], "Time#to_s"] }.freeze
    WRITTEN = { by: [*PRINTED[:by], *defs("strftime", "to_s"), "Time#to_fs"], calls: defs("strftime", "to_s"), core: [*PRINTED[:core], "Time#to_fs"] }.freeze
    reads "strftime", "(untyped) -> ::String", **FORMATTED
    reads "to_s", "() -> ::String", **PRINTED
    reads "to_fs", "(?untyped) -> ::String", **WRITTEN
    reads "to_formatted_s", "(?untyped) -> ::String", alias_of: "to_fs", **WRITTEN
    %w[rfc2822 rfc822].each do |name|
      reads name, "() -> ::String", by: [*WRITTEN[:by], *defs("to_fs")], calls: [*WRITTEN[:calls], *defs("to_fs")], core: WRITTEN[:core], **(name == "rfc822" ? { alias_of: "rfc2822" } : {})
    end
    reads "httpdate", "() -> ::String", core: ["Time#httpdate"]
    { "xmlschema" => {}, "iso8601" => { alias_of: "xmlschema" }, "rfc3339" => { alias_of: "xmlschema" } }.each do |name, more|
      reads name, "(?untyped) -> ::String", core: ["Time#iso8601", "Time#getlocal"], **more
    end

    { "past?" => ["Time#past?", "Time#<"], "future?" => ["Time#future?", "Time#>"], "today?" => ["Time#today?", "Time#to_date", "Date#=="],
      "tomorrow?" => ["Time#tomorrow?", "Time#to_date", "Date#=="], "yesterday?" => ["Time#yesterday?", "Time#to_date", "Date#=="] }.each do |name, core|
      reads name, "() -> bool", by: ["DateAndTime::Calculations##{name}"], core:
    end
    reads "next_day?", "() -> bool", by: ["DateAndTime::Calculations#tomorrow?"], core: ["Time#tomorrow?", "Time#to_date", "Date#=="], alias_of: "tomorrow?"
    reads "prev_day?", "() -> bool", by: ["DateAndTime::Calculations#yesterday?"], core: ["Time#yesterday?", "Time#to_date", "Date#=="], alias_of: "yesterday?"
    reads "between?", "(untyped, untyped) -> bool", core: ["Time#between?"]
    # Ruby's own < and > of Comparable, which give true or false or raise
    # whatever <=> gives.
    { "before?" => "<", "after?" => ">" }.each do |name, sign|
      gives "#{ZONED}##{name}", "(untyped) -> bool", by: defs("<=>"), closed: true, library_value: true, expands: "zoned_times",
        alias_of: sign, defined_by: "alias_method :#{name}, :#{sign}", shape: "(untyped)"
    end

    # The time that change is given moves the clock or the zone, and the
    # last line makes a new object.
    reads "change", "(untyped) -> ::#{ZONED}", makes: [ZONED]
    # A number for another time, and a zoned time for a duration or a
    # number. A checker that does not know an argument takes the first
    # overload that fits, so the first one takes no value and gives untyped:
    # only an argument known to be a time or a length reaches the others.
    # Two times that hold a DateTime differ by a Rational.
    PUT_BACK = [*defs("method_missing", "wrap_with_time_zone"), "DateAndTime::Zones#in_time_zone", "DateAndTime::Zones#time_with_zone"].freeze
    reads "-", "(bot) -> untyped | (::Time | ::#{ZONED}) -> (::Float | ::Rational) | (::ActiveSupport::Duration | ::Integer | ::Float | ::Rational) -> ::#{ZONED} | (untyped) -> untyped",
      by: ["Time#minus_with_coercion", "Time#minus_with_duration", "Time#change", "ActiveSupport::Duration#ago", *PUT_BACK], core: ["#{ZONED}#getutc", "Time#getutc", "Time#-", "Time#in_time_zone", "Time#advance", "Time#since", "Time#change",
        "Time::<<self#new", "Time::<<self#local", "ActiveSupport::Duration#until"],
      core_as: { "ActiveSupport::Duration#until" => "ActiveSupport::Duration#ago", **CORE_AS.slice("Time#-", "#{ZONED}#getutc"), "Time#+" => "Time#plus_with_duration", "Time#in_time_zone" => "DateAndTime::Zones#in_time_zone" }, makes: [ZONED]

    # The class each method gave in the conformance, for every zoned time
    # it made.
    CLASSES = gives.to_h do |row|
      type = row.fetch(:type).split(" -> ").last.delete_prefix("::")
      [row.fetch(:method).split("#", 2).last, type == "bool" ? %w[FalseClass TrueClass] : [type]]
    end.merge("-" => [ZONED, "Float", "Rational"]).freeze
    SEEN = { classes: CLASSES }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads the class of each method from its model of the object.
    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("classes").map { |name, classes| lean.tuple(lean.string(name), lean.list(classes.map { lean.string(_1) })) }
      lean.decide "agrees", lean.list(rows), about: "each method of a zoned time gave the class that its body gives for a Time."
    end

    def self.examples(_probe, _report) = nil
  end
end
