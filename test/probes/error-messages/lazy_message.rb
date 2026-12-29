# frozen_string_literal: true

# Run with the Shop bundle. A type of the normal result alone cannot
# distinguish a broken message from a normal assertion failure.
require "active_support"
require "active_support/test_case"

test = ActiveSupport::TestCase.new("trial")
{
  ArgumentError => [->(a) { "oops" }, ->(a, b) { "oops" }, ->(a:) { "oops" }],
  Minitest::Assertion => [-> { "oops" }, ->(a = 1) { "oops" }, ->(*a) { "oops" }]
}.each do |expected, messages|
  messages.each do |message|
    raise unless test.assert_equal(1, 1, message)
    begin
      test.assert_equal(1, 2, message)
      raise "expected failure"
    rescue expected => error
      raise unless expected == ArgumentError || error.message.include?("oops")
    end
  end
end
