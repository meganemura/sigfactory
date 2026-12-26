# frozen_string_literal: true

# An initialize of the app that a `new` on a library's class runs, or on a
# class that Struct.new makes there. Each hands it 5 in place of "a".
HOLD = "module Hold\n  def initialize(x, *) = @x = x\n  def get = @x\nend\nclass Own\n  include Hold\nend\nOwn.new(\"a\")\n"
SELF = "class Own\n  def initialize(x) = @x = x\n  def get = @x\nend\nOwn.new(\"a\")\n"
CASES = [
  ["N0 control", HOLD, "Own.new(\"a\").get", "Hold#get"],
  ["N0b control", "#{SELF}ONE = Struct.new(:terms).new(5)\n", "Own.new(\"a\").get", "Own#get"],
  ["N0c control", "require \"pathname\"\n#{SELF}ONE = Gem::Tasks.new(5) if defined?(Gem::Tasks)\n", "Own.new(\"a\").get", "Own#get"],
  ["N1 a struct that includes it", "#{HOLD}ONE = Struct.new(:terms) { include Hold }.new(5)\n", "ONE.terms.class; Struct.new(:t) { prepend Hold }.new(5).get", "Hold#get"],
  ["N2 a struct that prepends it", "#{HOLD}ONE = Struct.new(:terms) { prepend Hold }.new(5)\n", "ONE.get", "Hold#get"],
  ["N3 a struct in a def", "#{HOLD}def made(given) = Struct.new(:terms) { prepend Hold }.new(given)\nONE = made(5)\n", "ONE.get", "Hold#get"],
  ["N4 a struct with the module in it", "module Hold\n  def initialize(x, *) = @x = x\n  def get = @x\n  ONE = Struct.new(:terms) do\n    prepend Hold\n  end.new(5)\nend\nclass Own\n  include Hold\nend\nOwn.new(\"a\")\n", "Hold::ONE.get", "Hold#get"],
  ["N5 a library class with it", "require \"rubygems/package\"\n#{HOLD}Gem::Package::DigestIO.prepend(Hold)\nONE = Gem::Package::DigestIO.new(5, 1)\n", "ONE.get", "Hold#get"],
  ["N6 a library class opened", "require \"rubygems/package\"\nclass Gem::Package::DigestIO\n  def initialize(x, *) = @x = x\n  def get = @x\nend\nTWO = Gem::Package::DigestIO.new(\"a\")\nONE = Gem::Package::DigestIO.new(5, 1)\n", "ONE.get", "Gem::Package::DigestIO#get"],
  ["N7 a child of the library's registry", "require \"optparse\"\n#{SELF}ONE = OptionParser::Switch.new(5)\n", "Own.new(\"a\").get", "Own#get"],
  ["N8 a name through a module", "#{SELF}module Shelf\n  Pack = Own\nend\nmodule Hall\n  include Shelf\n  ONE = Pack.new(5)\nend\n", "Hall::ONE.get", "Own#get"],
  ["N9 a class given by a block", "#{SELF}class Module\n  def named(name, given) = const_set(name, given)\nend\nObject.named(:Pack, Own)\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N10 a name by a target of a loop", "#{SELF}for Pack in [Own] do end\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N11 a name by a rescue", "#{SELF}class Odd < StandardError\n  def self.new(*) = super\n  def pack = self\nend\n[Own].each { |given| (Pack, ) = given }\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N12 a name by a match", "#{SELF}Object.class_eval(\"Pa\" \"ck = Own\")\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N13 a name by an escape", "#{SELF}Object.class_eval(\"\\x50ack = Own\")\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N14 a name by a library", "require \"forwardable\"\n#{SELF}module Shelf\n  define_singleton_method(:const_missing) { |_| Own }\n  ONE = Pack.new(5)\nend\n", "Shelf::ONE.get", "Own#get"],
  ["N15 a name by an operator over a line", "#{SELF}Pack \\\n  = Own\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N16 a name in a nested target", "#{SELF}(Pack, OTHER), LAST = [Own, 1], 2\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N17 a last name in a list", "#{SELF}FIRST, *Pack = 1, Own\nONE = 1\n", "Own.new(\"a\").get", "Own#get"],
  ["N18 a nested last target", "#{SELF}FIRST, (OTHER, Pack) = 1, [1, Own]\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N19 a name with a value in it", "#{SELF}[\"Pack\"].each { |name| Object.class_eval(\"\#{name} = Own\") }\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N20 a part of a name with a value in it", "#{SELF}[\"Pa\"].each { |name| Object.class_eval(\"\#{name}ck = Own\") }\nONE = Pack.new(5)\n", "ONE.get", "Own#get"],
  ["N21 code that a value holds", "#{SELF}CODE = %w[Pack = Own]\nObject.class_eval(CODE.join(\" \"))\nONE = Pack.new(5)\n", "ONE.get", "Own#get"]
].freeze
