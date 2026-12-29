# frozen_string_literal: true

# Moves the clock of an object with the time helpers of Active Support's
# tests, from the real time, from a time that it was moved to, and inside
# the block of an earlier call, and hands the contract where the clock
# stood and what each call gave. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("traveled_time", application: false, plan: :required) do |check|
  require "active_support"
  require "active_support/time"
  require "active_support/test_case"

  day = 86_400
  started = Time.now
  real = -> { Process.clock_gettime(Process::CLOCK_REALTIME) }
  # The clock runs where two reads differ; else, how many days it stands
  # ahead of the real one.
  clock = lambda do
    first = Time.now
    sleep(0.002)
    next "real" unless Time.now == first

    ((first.to_f - real.call) / day).round
  end
  calls = {
    "travel_to" => ->(test, &block) { test.travel_to(started + (5 * day), &block) },
    "travel" => ->(test, &block) { test.travel(2 * day, &block) },
    "freeze_time" => ->(test, &block) { test.freeze_time(&block) },
    "travel_back" => ->(test) { test.travel_back }
  }
  value = Object.new
  seen = lambda do |test, name, with_block|
    inside = nil
    gave = begin
      with_block ? calls.fetch(name).call(test) { inside = clock.call; value } : calls.fetch(name).call(test)
    rescue RuntimeError
      "raised"
    end
    [inside, clock.call, gave.equal?(value) ? "the block's value" : gave.is_a?(String) ? gave : gave.inspect]
  end
  made = -> { Class.new { include ActiveSupport::Testing::TimeHelpers }.new }

  results = check.observing do
    check.holds("self in the block is the test, and Date.today and DateTime.now show the same time") do
      test = made.call
      test.instance_exec do
        travel_to(Time.utc(2030, 1, 2, 12)) { equal?(test) && Date.today.year == 2030 && DateTime.now.year == 2030 && Time.new.year == 2030 }
      end
    end
    check.holds("the clock drops the part of a second, but with with_usec: true only DateTime.now does") do
      test = made.call
      at = Time.at(started.to_i, 250_000, :usec)
      read = -> { [Time.now.usec, Time.new.usec, DateTime.now.sec_fraction] }
      [test.travel_to(at, &read), test.travel_to(at, with_usec: true, &read)] == [[0, 0, 0], [250_000, 250_000, 0]]
    end
    check.holds("a call with a block gives an earlier time back without its part of a second") do
      test = made.call
      test.travel_to(Time.at(started.to_i, 250_000, :usec), with_usec: true)
      kept = Time.now
      test.travel(day) { nil }
      [kept.usec, Time.now.usec, Time.now.to_i == kept.to_i] == [250_000, 0, true]
    ensure
      test.travel_back
    end
    check.holds("an error in the block sets the clock back too") do
      test = made.call
      test.travel(2 * day) { raise ArgumentError }
    rescue ArgumentError
      clock.call == "real"
    end
    check.holds("travel_back with a block runs it at the real time, gives its value, and moves the clock again") do
      test = made.call
      test.travel(3 * day) { [test.travel_back { [clock.call, value] }, clock.call] } == [["real", value], 3]
    end
    check.holds("the end of a test sets the clock back") do
      moved = nil
      test = Class.new(ActiveSupport::TestCase) { define_method(:test_moves) { travel(172_800); assert_equal(2, moved = clock.call) } }
      result = test.new("test_moves").run
      result.error? ? raise(result.failures.first.message) : [moved, clock.call] == [2, "real"]
    end
    named = calls.keys.flat_map { |name| name == "travel_back" ? [[name, name, false]] : [["#{name} with a block", name, true], [name, name, false]] }
    starts = {
      "real" => ->(test, &run) { run.call(test) },
      "moved" => ->(test, &run) { test.travel(3 * day); run.call(test) },
      "in a block" => ->(test, &run) { test.travel(3 * day) { run.call(test) } }
    }
    starts.transform_values do |start|
      named.sort_by { |label, *| label.end_with?("a block") ? 0 : 1 }.to_h do |label, name, with_block|
        test = made.call
        [label, start.call(test) { |moved| seen.call(moved, name, with_block) }]
      ensure
        test.travel_back
      end
    end
  end
  check.saw(results:)
end
