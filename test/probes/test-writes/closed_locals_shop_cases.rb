# A block of `setup`, `teardown`, or `test` closes over the body of its
# class, where a local may be written again after it, and it may change a
# list that another block made. The values are what the tests gave at run
# time, but for the controls.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "test/models/closed_locals_test.rb" => <<~RUBY
      require "test_helper"

      class ClosedLocalsTest < ActiveSupport::TestCase
        start = 1
        setup { @started = start }
        start = "s"

        turn = 1
        [1].each { turn = "s" }
        setup { @turned = turn }

        kept = 1
        setup { @kept = kept }

        setup do
          other = 1
          [1].each { other = "s" }
          @other = other
        end

        setup do
          one = 1
          @first = one
          [1].each { |one| @inner = one.to_s }
        end

        setup { @rows = [1] }
        setup { @rows << "s" }

        setup { @pushed = [1] }
        test("a push") { @pushed.push("s") }

        setup { @table = { "a" => 1 } }
        setup { @table["b"] = "s" }

        setup { @handed = [1] }
        setup { hand(@handed) }

        setup { @quiet = [1] }
        test("a read") { assert_equal 1, @quiet.size }

        def hand(list) = list << "s"
        def started = @started
        def turned = @turned
        def kept = @kept
        def other = @other
        def first = @first
        def rows = @rows
        def pushed = @pushed
        def table = @table
        def handed = @handed
        def quiet = @quiet
      end
    RUBY
  }
}.freeze
CASES = [
  ["a local written after the block", nil, '"s"', "ClosedLocalsTest#started"],
  ["a local that a loop writes", nil, '"s"', "ClosedLocalsTest#turned"],
  ["a local of the class body", nil, "1", "ClosedLocalsTest#kept"],
  ["a local of the block that a loop writes", nil, '"s"', "ClosedLocalsTest#other"],
  ["a local of the block", nil, "1", "ClosedLocalsTest#first"],
  ["a list that another block grows", nil, '[1, "s"]', "ClosedLocalsTest#rows"],
  ["a list that a test grows", nil, '[1, "s"]', "ClosedLocalsTest#pushed"],
  ["a hash that another block fills", nil, '{ "a" => 1, "b" => "s" }', "ClosedLocalsTest#table"],
  ["a list handed to a method", nil, '[1, "s"]', "ClosedLocalsTest#handed"],
  ["a list that is only read", nil, "[1]", "ClosedLocalsTest#quiet"]
].freeze
