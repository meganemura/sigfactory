# frozen_string_literal: true

# Try an existing file and a missing sibling in a fresh directory.
require_relative "../../../conformance"

Contracts::Conformance.run("file_fixtures", application: false, plan: :required) do |check|
  require "active_support"
  require "active_support/core_ext/class/attribute"
  require "active_support/testing/file_fixtures"
  require "pathname"
  require "tmpdir"

  test = Class.new { include ActiveSupport::Testing::FileFixtures }
  Dir.mktmpdir do |dir|
    test.file_fixture_path = dir
    File.write(File.join(dir, "receipt.txt"), "paid")
    instance = test.new
    ended = lambda do |name|
      path = check.observing { instance.file_fixture(name) }
      path.is_a?(Pathname) ? "pathname" : "other"
    rescue ArgumentError
      "raised"
    end
    check.saw(ends: { "found" => ended.("receipt.txt"), "missing" => ended.("missing.txt") })
  end
end
