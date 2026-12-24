# frozen_string_literal: true

# What a method gives its block with `yield` types the block's parameter, and
# what the block does with it: `Box.start { |box| keep(box) }` gives `keep` a
# Box. Each case has another way for a value of another class to reach `keep`,
# or for the block of another method to be the one that runs. `keep` puts its
# parameter in a list, since a method that gives back what it takes has a type
# of its own.
YIELDED = {
  "YB1 control" => ["", "Box.start { |box| keep(box) }"],
  "YB2 the def opened again" => ["class Box; def self.start = yield(1); end", "Box.start { |box| keep(box) }"],
  "YB3 a class below" => ["class Small < Box; def self.start = yield(1); end", "[Box, Small].last.start { |box| keep(box) }"],
  "YB4 a module put in front" => ["module Front; def start = yield(1); end\nBox.singleton_class.prepend(Front)", "Box.start { |box| keep(box) }"],
  "YB5 a def by its name" => ["Box.define_singleton_method(:start) { |&given| given.call(1) }", "Box.start { |box| keep(box) }"],
  "YB6 an object of its own def" => ["", "box = Box.new; def box.each_one = yield(1)\n    box.each_one { |one| keep(one) }"],
  "YB7 a list taken apart" => ["", "Box.list { |one| keep(one) }"],
  "YB8 a list, two parameters" => ["", "Box.list { |one, _| keep(one) }"],
  "YB9 the parameter written again" => ["", "Box.start { |box| box = 1 if box; keep(box) }"],
  "YB10 a parameter with a default" => ["", "Box.start { |_, other = 1| keep(other) }"],
  "YB11 a second parameter that nothing fills" => ["", "Box.start { |_, other| keep(other) }"],
  "YB12 a call by name" => ["", "Box.public_send(%w[start other].last) { |box| keep(box) }"],
  "YB13 an alias of another def" => ["class Box; class << self; alias start other; end; end", "Box.start { |box| keep(box) }"],
  "YB14 the block hands on what it takes" => ["", "Box.pass(1) { |one| Box.pass(one) { |two| keep(two) } }"],
  "YB15 the block hands on another value" => ["", "Box.pass(Box.new) { |one| Box.pass(one) { |two| keep(two) } }\n    Box.pass(1) { _1 }"],
  "YB16 an enumerator" => ["", "Box.to_enum(:other).each { |one| keep(one) }"],
  "YB17 a method as the block" => ["", "Box.other(&method(:keep))"],
  "YB18 an element of a list that the block changes" => ["", "box = Box.new\n    box.each_one { |_| box.ones << 1 }\n    box.each_one { |one| keep(one) }"],
  "YB19 the list itself, changed by the block" => ["", "box = Box.new\n    box.all { |ones| ones << 1 }\n    keep(box.ones.last)"],
  "YB20 a value that may not be there" => ["", "Box.maybe(false) { |box| keep(box) }"],
  "YB21 a write after the yield, in a loop" => ["", "Box.twice { |one| keep(one) }"],
  "YB22 another call of the method that keeps it" => ["", "Box.start { |box| keep(box) }\n    keep(1)"],
  "YB23 a second yield" => ["", "Box.two { |one| keep(one) }"],
  "YB24 a super with a block" => ["class Small < Box; def self.start = super { |box| yield 1 }; end", "Small.start { |box| keep(box) }"],
  "YB25 the block of a def that gives it away" => ["", "Box.given { |one| keep(one) }"],
  "YB26 the parameters of a numbered block" => ["", "Box.start { keep(_1) }"],
  "YB27 a block that a proc writes" => ["", "taking = proc { |one| keep(one) }\n    taking.call(1)\n    Box.start(&taking)"],
  "YB28 a destructured parameter" => ["", "Box.list { |(one)| keep(one) }"],
  "YB29 a block inside that takes another value" => ["", "Box.start { |box| [1].each { |box| keep(box) } }"],
  "YB30 a def whose rescue yields" => ["", "Box.rescued { |one| keep(one) }"]
}.freeze

CASES = YIELDED.map do |name, (beside, body)|
  [name, <<~RUBY, "User.new.run", "User#keep"]
    class Box
      def self.start
        box = new
        yield box
      ensure
        box&.name
      end

      def self.other = yield(1)

      def self.list = yield([1])

      def self.pass(one) = yield(one)

      def self.maybe(made)
        box = new if made
        yield box
      end

      def self.twice
        one = new
        2.times do
          yield one
          one = 1
        end
      end

      def self.two
        yield new
        yield 1
      end

      def self.given(&given)
        yield new
        given.call(1)
      end

      def self.rescued
        yield new
        raise ArgumentError
      rescue ArgumentError
        yield 1
      end

      def ones = @ones ||= [self]

      def each_one = ones.each { yield _1 }

      def all = yield(ones)

      def name = "a"
    end

    #{beside.gsub("\n", "\n    ")}

    class User
      def run
        #{body.gsub("\n", "\n    ")}
        @kept
      end

      private

      def keep(one)
        @kept = [one].last
      end
    end
  RUBY
end
