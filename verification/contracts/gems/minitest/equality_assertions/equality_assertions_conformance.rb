# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("equality_assertions", application: false, plan: :required) do |check|
  require "minitest"
  require "minitest/assertions"
  test = Minitest::Test.new("comparison")
  result = lambda do |actual, *message|
    value = check.observing { test.assert_equal(1, actual, *message) }
    value.equal?(true) ? "passed" : "other"
  rescue Minitest::Assertion
    "raised"
  end
  ends = { "equal" => result.(1), "different" => result.(2, :detail), "message" => result.(1, :detail) }
  raise "a hash is a valid message" unless result.(1, { diff: 2 }) == "passed"
  begin
    check.observing { test.assert_equal(1, 2, { diff: 2 }) }
    raise "different values compared equal"
  rescue Minitest::Assertion => error
    raise "missing hash message" unless error.message.include?("diff")
  end
  raise "a successful assertion called its message" unless result.(1, ->(n) { n }) == "passed"

  calls = 0
  message = -> { calls += 1; "details" }
  ends["lazy_pass"] = result.(1, message)
  raise "successful comparison evaluated its message" unless calls.zero?

  ends["lazy_fail"] = result.(2, message)
  raise "failure did not evaluate its message once" unless calls == 1

  def test.assert(*) = :other
  ends["overridden"] = result.(1)
  check.saw(ends:)
end
