# frozen_string_literal: true

# The syntax host forwards the value and block to the factory. This
# contract describes the target, never the outcome of a matcher.
require_relative "../../../contract"

module Contracts
  class ExpectTargets < Contract
    about "RSpec expect returns a value target for an argument and a block target for a block."
    stands_on "rspec-expectations",
      "lib/rspec/expectations/syntax.rb" => [
        "RSpec::Expectations::Syntax#expect: ::RSpec::Expectations::ExpectationTarget.for(value, block)"
      ],
      "lib/rspec/expectations/expectation_target.rb" => [
        "RSpec::Expectations::ExpectationTarget.for: if UndefinedValue.equal?(value)",
        "RSpec::Expectations::ExpectationTarget.for: BlockExpectationTarget.new(block)",
        "RSpec::Expectations::ExpectationTarget.for: ValueExpectationTarget.new(value)"
      ]
    at_run_time "value and block", :argument
    at_run_time "UndefinedValue", assumed: "the sentinel keeps Module's identity comparison"
    at_run_time "the target constructors", guarded: "makes checks both target classes for replacements of Class#new"
    observed_by "expect_targets_conformance"

    VALUE = "::RSpec::Expectations::ValueExpectationTarget"
    BLOCK = "::RSpec::Expectations::BlockExpectationTarget"
    # An explicit sentinel and a block can act as a block-only call.
    # Do not claim that passing both always raises.
    TYPE = "(untyped value) -> #{VALUE} | () { (?) -> untyped } -> #{BLOCK} | (?untyped value) ?{ (?) -> untyped } -> untyped"
    gives "RSpec::Matchers#expect", TYPE, makes: [VALUE, BLOCK].map { _1.delete_prefix("::") },
      by: ["RSpec::Expectations::Syntax#expect", "RSpec::Expectations::ExpectationTarget.for"]

    SEEN = [VALUE.delete_prefix("::"), BLOCK.delete_prefix("::"), "ArgumentError", "ArgumentError"].freeze

    def self.write(page)
      page.observed(targets: SEEN)
    end

    def self.certify(lean, report, _signatures)
      lean.decide "agrees", lean.list(report.fetch("observations").fetch("targets").map { lean.word(_1) }),
        about: "The target classes and both argument errors agree with the factory."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: <<~RBS)
        module RSpec
          module Expectations
            class ValueExpectationTarget
            end
            class BlockExpectationTarget
            end
          end
          module Matchers
            def expect: #{TYPE}
          end
        end
      RBS
      probe.accepts "host.expect(nil)", host: "::RSpec::Matchers", as: VALUE
      probe.accepts "host.expect { 1 }", host: "::RSpec::Matchers", as: BLOCK
      probe.refuses "host.expect(1, 2)", host: "::RSpec::Matchers", as: "untyped", because: "Ruby::UnresolvedOverloading"
    end
  end
end
