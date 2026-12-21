# frozen_string_literal: true

# The contract of blank? and present? of numbers, times, and dates: each
# body in Active Support is one literal, so a number, a Time, a Date, a
# DateTime, or a TimeWithZone is never blank and always present. A checker
# drops nil from `revoked_at` after `revoked_at.present?` only when the
# type of TimeWithZone's present? is the literal true. README.md beside
# this file says what it stands on.
#
# Boundary: this file reads what the conformance saw and writes
# signatures. It loads no gem of the application;
# never_blank_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class NeverBlank < Contract
    about "blank? and present? of numbers, times, dates, and zoned times give the literal that each body is: never blank, always present."
    # core_ext gives Object's blank? and present? bool first; these are
    # narrower declarations of the same names on five of its subclasses.
    after "core_ext"

    # The file of Active Support that defines both methods, for each owner.
    FILES = {
      "Numeric" => "lib/active_support/core_ext/object/blank.rb",
      "Time" => "lib/active_support/core_ext/object/blank.rb",
      "Date" => "lib/active_support/core_ext/date/blank.rb",
      "DateTime" => "lib/active_support/core_ext/date_time/blank.rb",
      "ActiveSupport::TimeWithZone" => "lib/active_support/time_with_zone.rb"
    }.freeze

    stands_on "activesupport",
      "lib/active_support/core_ext/object/blank.rb" => ["Numeric#blank?: false", "Numeric#present?: true", "Time#blank?: false", "Time#present?: true"],
      "lib/active_support/core_ext/date/blank.rb" => ["Date#blank?: false", "Date#present?: true"],
      "lib/active_support/core_ext/date_time/blank.rb" => ["DateTime#blank?: false", "DateTime#present?: true"],
      "lib/active_support/time_with_zone.rb" => ["ActiveSupport::TimeWithZone#blank?: false", "ActiveSupport::TimeWithZone#present?: true"]
    at_run_time "the receiver", free: "each body is one literal and reads nothing, not even self"
    # It calls each method on a value of each owner, and reads where Ruby
    # finds each one.
    observed_by "never_blank_conformance"
    assumes "no file of the application defines blank? or present? again on Numeric, Time, Date, DateTime, or ActiveSupport::TimeWithZone, or on a subclass of one"

    # The types the gem ships, which the pipeline writes too. A literal and
    # not bool: Steep and scarp drop nil after `x.present?` only when both
    # members of the union give a literal.
    FILES.each_key do |owner|
      gives "#{owner}#blank?", "() -> false", by: ["#{owner}#blank?"]
      gives "#{owner}#present?", "() -> true", by: ["#{owner}#present?"]
    end

    # What the conformance must see: what each call gave, and the file
    # Ruby names for each method.
    GAVE = FILES.keys.to_h { [_1, [false, true]] }.freeze
    SEEN = { "gave" => GAVE, "files" => FILES.to_h { |owner, file| [owner, [file, file]] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      # CoreExt writes these two standalone reopenings even when the
      # literal evidence is unavailable. Keep Object and other owners.
      page.rewrite do |text|
        text.gsub(/^class ::ActiveSupport::TimeWithZone\n  def (?:blank|present)\?: \(\) -> bool\nend\n/, "")
      end
      FILES.each_key do |owner|
        page.add("class ::#{owner}\n  def blank?: () -> false\n  def present?: () -> true\nend\n")
      end
    end

    # The owners as Lean names them.
    OWNERS = {
      "Numeric" => ".numeric", "Time" => ".time", "Date" => ".date", "DateTime" => ".dateTime",
      "ActiveSupport::TimeWithZone" => ".timeWithZone"
    }.freeze

    # Lean decides what each call gave and the returns the signatures of
    # the run write, against the ten literal bodies.
    def self.certify(lean, report, signatures)
      rows = report.fetch("observations").fetch("gave").map do |owner, (blank, present)|
        written = %w[blank? present?].map { lean.string(signatures.returns(owner, _1).to_s) }
        lean.tuple(OWNERS.fetch(owner), lean.tuple(blank.to_s, present.to_s), lean.tuple(*written))
      end
      lean.decide "agrees", lean.list(rows), about: "every owner gave not blank and present, and the written returns are those literals."
    end

    # The uses name only the five owners and nil, so they hold whether or
    # not a stage before declared present? on any other class.
    def self.examples(probe, _report)
      probe.accepts "1.present?", as: "true"
      probe.accepts "value.present? ? value : Time.now", value: "::Time?", as: "::Time"
      probe.accepts "value.blank? ? Date.today : value", value: "::Date?", as: "::Date"
      probe.accepts "value.present?", value: "::ActiveSupport::TimeWithZone?", as: "bool"
      probe.refuses "value", value: "::Time?", as: "::Time"
      probe.refuses "1.blank?", as: "true"
      probe.refuses "Time.now.present?(1)", as: "true", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
