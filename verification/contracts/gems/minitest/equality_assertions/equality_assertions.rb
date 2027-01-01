# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class EqualityAssertions < Contract
    about "A Rails test case returns true when assert_equal returns normally."

    OWNER = "Minitest::Assertions"
    EQUAL = "#{OWNER}#assert_equal"
    ASSERT = "#{OWNER}#assert"
    stands_on "minitest", "lib/minitest/assertions.rb" => [
      "Minitest::Assertions#assert_equal: def assert_equal exp, act, msg = nil",
      "Minitest::Assertions#assert: def assert test, msg = nil",
      "Minitest::Assertions#assert: true"
    ]
    at_run_time "the comparison and the message", free: "they may raise or change whether the test passes, but assert ends in true"
    observed_by "equality_assertions_conformance"

    gives "%{test_case}#assert_equal", "(top, top, ?(::String | ::Symbol | nil | ^() -> ::String)) -> true",
      expands: "equality_tests", answered_by: OWNER, closed: true, by: [EQUAL, ASSERT], calls: [ASSERT]

    SEEN = { "equal" => "passed", "different" => "raised", "message" => "passed", "lazy_pass" => "passed", "lazy_fail" => "raised", "overridden" => "other" }.freeze

    def self.write(page)
      page.observed(ends: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      ends = report.fetch("observations").fetch("ends")
      lean.decide "agrees", lean.list(SEEN.keys.map { |key| lean.tag(ends.fetch(key)) }), about: "An override can change the result of assert_equal."
    end

    def self.examples(_probe, _report) = nil
  end
end
