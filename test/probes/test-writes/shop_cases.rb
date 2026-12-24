# An instance variable that a block of `setup`, `teardown`, or `test` writes
# is one of the test, where the block is Rails' own to run. Each case reads a
# variable after such a write, in a way that finds another value than the
# first write of the text gives.
# The values are what the tests gave at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/written_box.rb" => <<~RUBY,
      class WrittenBox
        def initialize
          @told = 1
          @sent = 1
          @moved = 1
          @named = 1
          @made = 1
        end

        def told = @told
        def sent = @sent
        def moved = @moved
        def named = @named
        def made = @made
      end
    RUBY
    "test/support/written.rb" => <<~RUBY,
      module SharedWrites
        extend ActiveSupport::Concern
        included do
          setup { @shared = "s" }
        end
        def shared = @shared
      end
    RUBY
    "test/models/written_test.rb" => <<~RUBY
      require "test_helper"
      require "support/written"

      class PlainWritesTest < ActiveSupport::TestCase
        setup do
          @one = 1
          @late = "s" if name.include?("late")
          [2].each { @each = _1 }
          @first, @second = 1, "s"
          WrittenBox.new.instance_exec { @sent = "s" }
          Thread.new { @threaded = :a }.join
        end

        teardown { @one = "gone" }

        test("a write in a test") { @tested = 1.5 }

        def one = @one
        def late = @late
        def each = @each
        def second = @second
        def threaded = @threaded
        def tested = @tested
      end

      class BelowWritesTest < PlainWritesTest
        setup { @one = :below }
        def below = one
      end

      class SharedWritesTest < ActiveSupport::TestCase
        include SharedWrites
        setup { @shared = 1 }
        def mine = @shared
      end

      class NamedSetupTest < ActiveSupport::TestCase
        block = proc { @named = "s" }
        setup(&block)
        def named = @named
      end

      class MixedLineTest < ActiveSupport::TestCase
        setup { @here = 1 }; WrittenBox.new.instance_exec { @made = "s" }
        setup { @a = 1; def self.odd = @a = "s" }
        def a = @a
      end
    RUBY
  }
}.freeze
CASES = [
  ["after a teardown", nil, '"gone"', "PlainWritesTest#one"],
  ["by a class below", nil, ":below", "PlainWritesTest#one"],
  ["read below", nil, ":below", "BelowWritesTest#below"],
  ["on a condition", nil, "nil", "PlainWritesTest#late"],
  ["on a condition that holds", nil, '"s"', "PlainWritesTest#late"],
  ["in an iterator", nil, "2", "PlainWritesTest#each"],
  ["by a multiple write", nil, '"s"', "PlainWritesTest#second"],
  ["in a thread", nil, ":a", "PlainWritesTest#threaded"],
  ["in a test", nil, "1.5", "PlainWritesTest#tested"],
  ["another object in the block", nil, '"s"', "WrittenBox#sent"],
  ["by a concern", nil, '"s"', "SharedWrites#shared"],
  ["by a concern, read in the test", nil, '"s"', "SharedWritesTest#mine"],
  ["beside a concern", nil, "1", "SharedWrites#shared"],
  ["a block with a name on the test", nil, '"s"', "NamedSetupTest#named"],
  ["another object on the line", nil, '"s"', "WrittenBox#made"],
  ["a def in the block", nil, "1", "MixedLineTest#a"]
].freeze
