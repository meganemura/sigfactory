# frozen_string_literal: true

# A test gets the path of a file fixture if the file exists. The
# conformance uses its own directory and never loads the application's tests.

require_relative "../../../contract"

module Contracts
  class FileFixtures < Contract
    about "Active Support's file_fixture returns a Pathname or raises."

    METHOD = "ActiveSupport::Testing::FileFixtures#file_fixture"
    stands_on "activesupport", "lib/active_support/testing/file_fixtures.rb" => [
      "ActiveSupport::Testing::FileFixtures#file_fixture: path = Pathname.new(File.join(file_fixture_path, fixture_name))",
      "ActiveSupport::Testing::FileFixtures#file_fixture: raise ArgumentError, msg % [file_fixture_path, fixture_name]"
    ]
    at_run_time "file_fixture_path and the fixture name", free: "a failed join or construction raises before a value can return"
    at_run_time "whether the path exists", free: "the test selects between returning the new path and raising"
    at_run_time "the local path at return", guarded: "the gem withholds the type when a tracer in checked code or a library frame writer may change the local"
    observed_by "file_fixtures_conformance"

    gives "%{test_case}#file_fixture", "(untyped fixture_name) ?{ (untyped) -> untyped } -> ::Pathname",
      expands: "fixture_tests", answered_by: "ActiveSupport::Testing::FileFixtures", closed: true, by: [METHOD], makes: "Pathname", kept_names: ["raise"]

    SEEN = { "found" => "pathname", "missing" => "raised" }.freeze

    def self.write(page)
      page.observed(ends: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("ends")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tag(seen.fetch(call)) }), about: "Only the existing file gave a path."
    end

    def self.examples(_probe, _report) = nil
  end
end
