# frozen_string_literal: true

# The contract of the names an ActiveSupport::TimeWithZone answers for
# Time. The class defines the readers of a time itself and sends every
# other name on in method_missing, to the Time of its zone's clock, so
# monday?, beginning_of_day, and round are methods of a zoned time that no
# def holds. A skeleton that lists only the defs refuses each such call,
# so the gem declares them, untyped, wherever it writes the class.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; forwarded_time_methods_conformance.rb
# calls them.

require_relative "../../../contract"

module Contracts
  class ForwardedTimeMethods < Contract
    about "An ActiveSupport::TimeWithZone answers each public method of Time that it does not define itself, untyped."

    stands_on "activesupport",
      "lib/active_support/time_with_zone.rb" => [
        "ActiveSupport::TimeWithZone#method_missing: wrap_with_time_zone time.__send__(...)",
        "ActiveSupport::TimeWithZone#time: @time ||= incorporate_utc_offset(@utc, utc_offset)",
        "ActiveSupport::TimeWithZone#incorporate_utc_offset: time + offset"
      ]
    at_run_time "the public methods of Time", free: "the gem reads them in the booted app (the forwarded_time_methods expansion), " \
      "so a method that a gem or the app adds to Time is one of them"
    at_run_time "the local time a TimeWithZone was made with", free: "Active Support makes each with a Time. One made by hand with a DateTime " \
      "answers the names of DateTime, and a name declared untyped says nothing of the value it gives"
    observed_by "forwarded_time_methods_conformance"

    OWNER = "ActiveSupport::TimeWithZone"
    BY = ["#{OWNER}#method_missing", "#{OWNER}#time", "#{OWNER}#incorporate_utc_offset"].freeze
    # Any arguments, any block, and no type for the result: a Time comes
    # back in the zone, a Range of times as a Range of zoned times, and
    # any other value as it is, and the contract reads none of the methods.
    TYPE = "(*untyped, **untyped) ?{ (*untyped, **untyped) -> untyped } -> untyped"
    answers "#{OWNER}#%{statement}", TYPE, by: BY, answered_by: "#{OWNER}#method_missing", expands: "forwarded_time_methods"

    # What the conformance must see. A row holds, for one name, whether
    # the zoned class has a public method of it, how Time holds it, and who
    # answered the call. `declared` says of the names Reflect reads that
    # each call went to the Time with its arguments and its block, and that
    # the zoned class defines every other public name of Time.
    ROWS = {
      "monday?" => [false, "public", "time"], "hour" => [true, "public", "own"], "time_zone" => [true, "absent", "own"],
      "first_hour" => [false, "private", "time"], "no_such_thing" => [false, "absent", "none"]
    }.freeze
    SEEN = { rows: ROWS, declared: { "sent" => true, "complete" => true }, gave: {
      "monday?" => "TrueClass", "beginning_of_day" => OWNER, "round" => OWNER, "all_day" => "Range", "seconds_since_midnight" => "Float"
    } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads who answers each name from its model of the call.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      flag = ->(value) { value == true ? "true" : "false" }
      # Lean keeps the words public and private for itself.
      held = { "public" => "shown", "private" => "hidden", "absent" => "absent" }
      rows = seen.fetch("rows").values.map { |zoned, how, answer| lean.tuple(flag.(zoned), lean.tag(held.fetch(how)), lean.tag(answer)) }
      declared = seen.fetch("declared")
      lean.decide "agrees", lean.list(rows), flag.(declared.fetch("sent")), flag.(declared.fetch("complete")),
        about: "A zoned time answered its own names, sent the rest to its Time, and raised for a name neither has."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class ZonedStamp\n  def monday?: #{TYPE}\n  def next_occurring: #{TYPE}\n  def all_day: #{TYPE}\nend\n")
      probe.accepts "stamp.monday?", stamp: "::ZonedStamp", as: "untyped"
      probe.accepts "stamp.next_occurring(:monday)", stamp: "::ZonedStamp", as: "untyped"
      probe.accepts "stamp.all_day { |time| time }", stamp: "::ZonedStamp", as: "untyped"
      probe.refuses "stamp.mnday?", stamp: "::ZonedStamp", because: "Ruby::NoMethod"
    end
  end
end
