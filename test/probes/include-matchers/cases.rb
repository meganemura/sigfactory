# frozen_string_literal: true

# RSpec's matcher `include` in a spec is no call that mixes a module in, and
# the options after a module are no module. Each case has a class that
# writes another value in the variable than the module does, so a call that
# does mix the module into it must keep the variable untyped.
PARCEL = "module Signed\n  def sign\n    @mark = \"x\"\n  end\n\n  def mark = @mark\nend\n\nclass Parcel\n  include Signed\nend\n\n" \
         "class Crate\n  def stamp = @mark = 1\nend\n"
STAMPED = "Crate.new.tap(&:stamp).mark"

CASES = [
  ["a matcher (right)", { "probe.rb" => PARCEL, "spec/crate_spec.rb" => "def go(marks, mark) = expect(marks).to include(mark)\n" }, "Parcel.new.tap(&:sign).mark", "Signed#mark"],
  ["the options of a setting (right)", { "probe.rb" => PARCEL, "spec/helper.rb" => "module Helpers\nend\ndef go(config) = config.include(Helpers, type: :request)\n" },
   "Parcel.new.tap(&:sign).mark", "Signed#mark"],
  ["a call beside a matcher", { "probe.rb" => PARCEL, "spec/crate_spec.rb" => "def go(marks, mark) = expect(marks).to include(mark)\nclass Crate\n  one = Signed\n  include one\nend\n" }, STAMPED, "Signed#mark"],
  ["a class that answers expect", { "probe.rb" => PARCEL, "spec/crate_spec.rb" => <<~RUBY }, STAMPED, "Signed#mark"],
    class Crate
      def self.expect(_one) = self
      def self.to(_one) = self
      def self.go(one) = expect(one).to(include(one))
    end
    Crate.go(Signed)
  RUBY
  ["a block in what an expectation is given", { "probe.rb" => PARCEL, "spec/crate_spec.rb" => <<~RUBY }, STAMPED, "Signed#mark"],
    class Example
      def expect(_one) = self
      def to(_one) = self
      def go(one) = expect(1).to(Crate.class_eval { include one })
    end
    Example.new.go(Signed)
  RUBY
  ["a matcher's name outside a spec", { "probe.rb" => PARCEL, "marks.rb" => <<~RUBY }, STAMPED, "Signed#mark"],
    class Crate
      class << self
        define_method([:exp, :ect].join) { |_one| self }
        def to(_one) = self
        def go(one) = expect(one).to(include(one))
      end
    end
    Crate.go(Signed)
  RUBY
  ["a list beside the options", { "probe.rb" => PARCEL, "spec/helper.rb" => "def go(config, list) = config.include(*list, **{})\ngo(Crate, [Signed])\n" }, STAMPED, "Signed#mark"],
  ["a module that no text names beside the options", { "probe.rb" => PARCEL, "spec/helper.rb" => <<~RUBY }, STAMPED, "Signed#mark"]
    class Settings
      def include(one, **) = Crate.include(one)
    end
    def go(config, one) = config.include(one, type: :request)
    go(Settings.new, Signed)
  RUBY
].freeze
