# An instance variable that a block of `setup`, `teardown`, or `test` writes
# is one of the test, where the block is Rails' own to run. Each case reads a
# variable after such a write, in a way that finds another value than the
# first write of the text gives. Here the block goes to a `setup` of the
# tests' own, which runs it on another object.
# The values are what the tests gave at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/written_box.rb" => <<~RUBY,
      class WrittenBox
        def initialize
          @told = 1
          @moved = 1
          @named = 1
        end

        def told = @told
        def moved = @moved
        def named = @named
      end
    RUBY
    "test/support/written.rb" => <<~RUBY,
      class LoudTest < ActiveSupport::TestCase
        def self.setup(&block) = WrittenBox.new.instance_exec(&block)
      end

      module Boxes
        def setup(&block) = WrittenBox.new.instance_exec(&block)
      end
    RUBY
    "test/models/written_test.rb" => <<~RUBY
      require "test_helper"
      require "support/written"

      class OwnSetupTest < LoudTest
        setup { @told = "s" }
        def told = @told
      end

      class BoxedSetupTest < ActiveSupport::TestCase
        extend Boxes
        setup { @moved = "s" }
      end

      class NamedSetupTest < ActiveSupport::TestCase
        block = proc { @named = "s" }
        setup(&block)
        def named = @named
        def use = WrittenBox.new.tap { |box| box.instance_exec(&self.class.kept) }
        def self.kept = proc { @named = "s" }
      end
    RUBY
  }
}.freeze
CASES = [
  ["a setup of the test's own", nil, '"s"', "WrittenBox#told"],
  ["no write by a setup of its own", nil, "nil", "OwnSetupTest#told"],
  ["a setup of a module", nil, '"s"', "WrittenBox#moved"],
  ["a block with a name", nil, '"s"', "WrittenBox#named"],
  ["a block with a name on the test", nil, '"s"', "NamedSetupTest#named"]
].freeze
