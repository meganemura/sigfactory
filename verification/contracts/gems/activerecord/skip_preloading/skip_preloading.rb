# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class SkipPreloading < Contract
    about "QueryMethods returns the relation itself after setting its skip-preloading flag."
    stands_on "activerecord", "lib/active_record/relation/query_methods.rb" => [
      "ActiveRecord::QueryMethods#skip_preloading!: self.skip_preloading_value = true",
      "ActiveRecord::QueryMethods#skip_preloading!: self"
    ]
    at_run_time "the previous flag", free: "the return expression is self regardless of the flag and the setter result"
    observed_by "skip_preloading_conformance"

    gives "ActiveRecord::QueryMethods#skip_preloading!", "() ?{ (untyped) -> untyped } -> self",
      by: "ActiveRecord::QueryMethods#skip_preloading!"

    SEEN = %w[self self self delegated].freeze

    def self.write(page)
      page.observed(results: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      lean.decide "agrees", lean.list(results.map { lean.string(_1) }), lean.string(gives.fetch(0).fetch(:type)),
        about: "The relation returns itself. The collection delegates to a different receiver."
    end

    def self.examples(_probe, _report) = nil
  end
end
