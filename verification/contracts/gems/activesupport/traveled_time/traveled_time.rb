# frozen_string_literal: true

# The contract of travel_to, travel, and freeze_time of a test: what the
# clock shows, for how long, and what the call gives. README.md beside
# this file says what it stands on.
#
# Only travel_to gives the gem a type. The conformance moves the clock.

require_relative "../../../contract"

module Contracts
  class TraveledTime < Contract
    about "travel_to, travel, and freeze_time stop the clock: for the block, whose value they give, or until travel_back, and then they give nil; a block with self of the test, and a second block inside the first raises. It speaks of travel_back with no block."
    after "zone_times"

    stands_on "activesupport",
      "lib/active_support/testing/time_helpers.rb" => [
        "ActiveSupport::Testing::TimeHelpers#travel: travel_to Time.now + duration, with_usec: with_usec, &block",
        "ActiveSupport::Testing::TimeHelpers#freeze_time: travel_to date_or_time, with_usec: with_usec, &block",
        "ActiveSupport::Testing::TimeHelpers#travel_to: raise travel_to_nested_block_call",
        "ActiveSupport::Testing::TimeHelpers#travel_to: stubs.stub_object(Time, :now) { at(now) }",
        "ActiveSupport::Testing::TimeHelpers#travel_to: yield",
        "ActiveSupport::Testing::TimeHelpers#travel_to: travel_to stubbed_time",
        "ActiveSupport::Testing::TimeHelpers#travel_to: travel_back",
        "ActiveSupport::Testing::TimeHelpers#travel_back: simple_stubs.unstub_all!",
        "ActiveSupport::Testing::TimeHelpers#after_teardown: travel_back"
      ]
    at_run_time "the clock", free: "the model counts days from the real time, so it holds for any"
    observed_by "traveled_time_conformance"
    gives "ActiveSupport::Testing::TimeHelpers#travel_to", "[A] (untyped, ?with_usec: untyped) ?{ () -> A } -> A?", by: "ActiveSupport::Testing::TimeHelpers#travel_to"

    # By the clock at the start and the call: the clock inside the block,
    # the clock after the call, and what the call gave. The clock is "real"
    # or the days that it stands ahead.
    SEEN = {
      results: {
        "real" => {
          "travel_to with a block" => [5, "real", "the block's value"], "travel with a block" => [2, "real", "the block's value"], "freeze_time with a block" => [0, "real", "the block's value"],
          "travel_to" => [nil, 5, "nil"], "travel" => [nil, 2, "nil"], "freeze_time" => [nil, 0, "nil"], "travel_back" => [nil, "real", "nil"]
        },
        "moved" => {
          "travel_to with a block" => [5, 3, "the block's value"], "travel with a block" => [5, 3, "the block's value"], "freeze_time with a block" => [3, 3, "the block's value"],
          "travel_to" => [nil, 5, "nil"], "travel" => [nil, 5, "nil"], "freeze_time" => [nil, 3, "nil"], "travel_back" => [nil, "real", "nil"]
        },
        "in a block" => {
          "travel_to with a block" => [nil, 3, "raised"], "travel with a block" => [nil, 3, "raised"], "freeze_time with a block" => [nil, 3, "raised"],
          "travel_to" => [nil, 5, "nil"], "travel" => [nil, 5, "nil"], "freeze_time" => [nil, 3, "nil"], "travel_back" => [nil, "real", "nil"]
        }
      }
    }.freeze
    STARTS = { "real" => [".real", false], "moved" => ["(.stands 3)", false], "in a block" => ["(.stands 3)", true] }.freeze
    CALLS = { "travel_to" => "(.to 5)", "travel" => "(.by 2)", "freeze_time" => ".freeze", "travel_back" => ".back" }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      rows = SEEN.fetch(:results).flat_map do |start, calls|
        calls.keys.map do |call|
          inside, after, gave = results.fetch(start).fetch(call)
          name = call.delete_suffix(" with a block")
          gives = { "the block's value" => ".value", "nil" => ".nothing", "raised" => ".raised" }.fetch(gave)
          lean.tuple(*STARTS.fetch(start), CALLS.fetch(name), name != call, lean.tuple(inside ? "(some #{clock(inside)})" : "none", clock(after), gives))
        end
      end
      lean.decide "agrees", lean.list(rows), lean.string(gives.fetch(0).fetch(:type)), about: "The clock stood where the model puts it, inside the block and after the call."
    end

    def self.clock(seen) = seen == "real" ? ".real" : "(.stands #{Integer(seen)})"
    private_class_method :clock

    def self.examples(_probe, _report) = nil
  end
end
