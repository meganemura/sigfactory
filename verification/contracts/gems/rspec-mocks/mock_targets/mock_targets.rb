# frozen_string_literal: true

# The three syntax methods return different objects. A receiver of "to"
# is an allowance target. The object passed to it is a receive matcher.
require_relative "../../../contract"

module Contracts
  class MockTargets < Contract
    about "RSpec constructs an allowance target for one object or for every instance, and a matcher for receive."
    stands_on "rspec-mocks", "lib/rspec/mocks/syntax.rb" => [
      "RSpec::Mocks::Syntax#allow: AllowanceTarget.new(target)",
      "RSpec::Mocks::Syntax#allow_any_instance_of: AnyInstanceAllowanceTarget.new(klass)",
      "RSpec::Mocks::Syntax#receive: Matchers::Receive.new(method_name, block)"
    ]
    at_run_time "the subject, message and optional block", :argument
    at_run_time "the target and matcher constructors", guarded: "makes checks each class for replacements of Class#new"
    observed_by "mock_targets_conformance"

    BUILDS = {
      "allow" => "RSpec::Mocks::AllowanceTarget",
      "allow_any_instance_of" => "RSpec::Mocks::AnyInstanceAllowanceTarget",
      "receive" => "RSpec::Mocks::Matchers::Receive"
    }.freeze
    TYPES = BUILDS.transform_values { "(untyped) ?{ (?) -> untyped } -> ::#{_1}" }.freeze
    BUILDS.each do |method, made|
      gives "RSpec::Mocks::ExampleMethods##{method}", TYPES.fetch(method), makes: [made],
        by: ["RSpec::Mocks::Syntax##{method}"]
    end

    SEEN = BUILDS.values.flat_map { |made| ["ArgumentError", made, "ArgumentError"] * 2 }.freeze

    def self.write(page)
      page.observed(targets: SEEN)
    end

    def self.certify(lean, report, _signatures)
      lean.decide "agrees", lean.list(report.fetch("observations").fetch("targets").map { lean.word(_1) }),
        about: "The installed syntax chooses the right class with one argument, with or without a block."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: <<~RBS)
        module RSpec
          module Mocks
            class AllowanceTarget
            end
            class AnyInstanceAllowanceTarget
            end
            module Matchers
              class Receive
              end
            end
            module ExampleMethods
              def allow: #{TYPES.fetch("allow")}
              def allow_any_instance_of: #{TYPES.fetch("allow_any_instance_of")}
              def receive: #{TYPES.fetch("receive")}
            end
          end
        end
      RBS
      BUILDS.each do |method, made|
        probe.accepts "host.#{method}(:placed)", host: "::RSpec::Mocks::ExampleMethods", as: "::#{made}"
        probe.accepts "host.#{method}(nil) { 1 }", host: "::RSpec::Mocks::ExampleMethods", as: "::#{made}"
        probe.refuses "host.#{method}(1, 2)", host: "::RSpec::Mocks::ExampleMethods", as: "::#{made}", because: "Ruby::UnexpectedPositionalArgument"
      end
    end
  end
end
