# frozen_string_literal: true

# A call that is no `send` takes the name of a private method from a value and
# hands the method :odd. No text calls it so, and the type comes from `one`
# alone. Each value is what Ruby 3.4 gave. Run with bin/probe.
HELD = "class Crate\n  def one = held(1)\n  attr_reader :kept\n\n  private\n\n  def held(item) = @kept = item\nend\n"
KEY = "%w[he ld].join.to_sym"
CASES = [
  ["control", HELD, "Crate.new.tap(&:one).kept", "Crate#kept"],
  ["an enumerator", "#{HELD}class Other\n  def go(crate, name, memo) = crate.enum_for(name, memo).first(1)\nend\n", "Crate.new.tap { |x| Other.new.go(x, #{KEY}, :odd) }.kept", "Crate#kept"],
  ["a compiled string", "#{HELD}class Other\n  def go(code) = RubyVM::InstructionSequence.compile(code).eval\nend\n", "Crate.new.tap { |x| $crate = x; Other.new.go(\"$crate.send(:\#{#{KEY}}, :odd)\") }.kept", "Crate#kept"],
  ["a delegator", "require \"forwardable\"\n#{HELD}class Other\n  extend Forwardable\n  def initialize(crate) = @crate = crate\n  def self.make(name) = def_delegator(:@crate, name, :other)\n  def go(memo) = other(memo)\nend\n", "Other.make(#{KEY}); Crate.new.tap { |x| Other.new(x).go(:odd) }.kept", "Crate#kept"],
  *{ "a delegator of one object" => "def_single_delegator(:@crate, name, :other)", "delegators of one object" => "def_single_delegators(:@crate, name)", "a delegate of one object" => "single_delegate([name] => :@crate)" }.map do |name, line|
    run = name == "a delegator of one object" ? "other" : "send(#{KEY}, :odd)"
    call = run == "other" ? "Other.other(:odd)" : "Other.#{run}"
    [name, "require \"forwardable\"\n#{HELD}class Other\n  extend SingleForwardable\n  def self.make(crate, name)\n    @crate = crate\n    #{line}\n  end\nend\n", "Crate.new.tap { |x| Other.make(x, #{KEY}); #{call} }.kept", "Crate#kept"]
  end
].concat([
  ["an enumerator by its name", "crate.send(:enum_for, name, memo)"],
  ["a method object of an enumerator", "crate.method(:enum_for).call(name, memo)"],
  ["an enumerator as a block", ":enum_for.to_proc.call(crate, name, memo)"]
].map { |name, call| [name, "#{HELD}class Other\n  def go(crate, name, memo) = #{call}.first(1)\nend\n", "Crate.new.tap { |x| Other.new.go(x, #{KEY}, :odd) }.kept", "Crate#kept"] }).freeze
