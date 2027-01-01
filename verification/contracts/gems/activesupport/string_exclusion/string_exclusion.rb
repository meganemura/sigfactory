# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class StringExclusion < Contract
    about "String exclusion negates Ruby's substring test."
    stands_on "activesupport", "lib/active_support/core_ext/string/exclude.rb" => [
      "String#exclude?: !include?(string)"
    ]
    at_run_time "the two strings", free: "whether the substring occurs or not, negating the comparison yields a boolean"
    at_run_time "the receiver's implementation", guarded: "require standard inclusion and negation and withhold the type for replacements"
    observed_by "string_exclusion_conformance"

    gives "String#exclude?", "(untyped string) ?{ (untyped) -> untyped } -> bool", by: "String#exclude?",
      core: %w[String#include? TrueClass#! FalseClass#!], closed: true, expands: "string_inclusion"

    SEEN = %w[false true false true].freeze
    def self.write(page)
      page.observed(results: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      lean.decide "agrees", lean.list(results.map { lean.string(_1) }), lean.string(gives.fetch(0).fetch(:type)),
        about: "The substring, absent text, empty string and coercion cases agree with negated membership."
    end

    def self.examples(_probe, _report) = nil
  end
end
