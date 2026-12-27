# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class DateMarkers < Contract
    about "The marker methods defined on Date, DateTime, Time and TimeWithZone give true."

    FILES = {
      "Date#acts_like_date?" => "lib/active_support/core_ext/date/acts_like.rb",
      "DateTime#acts_like_date?" => "lib/active_support/core_ext/date_time/acts_like.rb",
      "DateTime#acts_like_time?" => "lib/active_support/core_ext/date_time/acts_like.rb",
      "Time#acts_like_time?" => "lib/active_support/core_ext/time/acts_like.rb",
      "ActiveSupport::TimeWithZone#acts_like_time?" => "lib/active_support/time_with_zone.rb"
    }.freeze
    stands_on "activesupport",
      "lib/active_support/core_ext/date/acts_like.rb" => ["Date#acts_like_date?: true"],
      "lib/active_support/core_ext/date_time/acts_like.rb" => ["DateTime#acts_like_date?: true", "DateTime#acts_like_time?: true"],
      "lib/active_support/core_ext/time/acts_like.rb" => ["Time#acts_like_time?: true"],
      "lib/active_support/time_with_zone.rb" => ["ActiveSupport::TimeWithZone#acts_like_time?: true"]
    at_run_time "the receiver", free: "the body reads nothing and returns the literal true"
    observed_by "date_markers_conformance"

    FILES.each_key do |name|
      gives name, "() ?{ (untyped) -> untyped } -> true", by: [name], closed: true
    end

    GAVE = FILES.keys.to_h { [_1, true] }.freeze

    def self.write(page)
      page.observed(gave: GAVE, files: FILES)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("gave").map { |name, result| lean.tuple(lean.string(name), result.to_s) }
      lean.decide "agrees", lean.list(rows), about: "All five marker calls returned their literal."
    end

    def self.examples(_probe, _report) = nil
  end
end
