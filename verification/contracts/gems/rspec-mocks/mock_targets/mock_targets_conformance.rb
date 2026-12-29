# frozen_string_literal: true

# Construct the targets without installing any stubs on a real object.
require_relative "../../../conformance"

Contracts::Conformance.run("mock_targets", plan: :required) do |check|
  require "rspec/mocks"
  host = Object.new.extend(RSpec::Mocks::ExampleMethods)
  names = %i[allow allow_any_instance_of receive]
  check.holds("the example methods supply the three definitions") do
    names.all? { host.method(_1).owner == RSpec::Mocks::ExampleMethods }
  end
  targets = check.observing do
    names.flat_map do |name|
      [nil, proc { raise "unexpected yield" }].flat_map do |block|
        [[], [:placed], [:placed, :again]].map do |args|
          host.public_send(name, *args, &block).class.name
        rescue ArgumentError
          "ArgumentError"
        end
      end
    end
  end
  check.saw(targets:)
end
