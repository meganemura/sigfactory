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
  def test.assert(*) = :other
  ends["overridden"] = result.(1)
  check.saw(ends:)
end
