# frozen_string_literal: true

# Check the factory against the locked gem without running an example.
require_relative "../../../conformance"

Contracts::Conformance.run("expect_targets", plan: :required) do |check|
  require "rspec/expectations"
  host = Object.new.extend(RSpec::Matchers)
  check.holds("the syntax is installed on the matcher host") { host.method(:expect).owner == RSpec::Matchers }
  targets = check.observing do
    [-> { host.expect(nil) }, -> { host.expect { raise "unexpected yield" } },
     -> { host.expect }, -> { host.expect(false) { 1 } }].map do |call|
      call.call.class.name
    rescue ArgumentError
      "ArgumentError"
    end
  end
  check.saw(targets:)
end
