# frozen_string_literal: true

# A module's variable, where a text mixes the module into one more class
# while the program runs. No signature says so, so the variable may have a
# type, and that type holds what the class writes on it.
module LateHosts
  SIGNED = "module Signed\n  def seal = @seal = 1\n  def sealed = @seal\nend\nclass Parcel\n  include Signed\nend\n"
  CRATE = "class Crate\n  def relabel = @seal = \"s\"\nend\n"
  WROTE = "c = Crate.new; c.seal; c.relabel; c.sealed"

  # Each way, with the text after the module and the expression.
  WAYS = {
    "in a block over a list" => ["#{CRATE}[Crate].each { |one| one.include Signed }\n", WROTE],
    "in class_eval" => ["#{CRATE}Crate.class_eval { include Signed }\n", WROTE],
    "in a def" => ["#{CRATE}class Setup\n  def run(one) = one.include(Signed)\nend\nSetup.new.run(Crate)\n", WROTE],
    "by send" => ["#{CRATE}Crate.send(:include, Signed)\n", WROTE],
    "by a constant of another name" => ["#{CRATE}Other = Signed\n[Crate].each { |one| one.include Other }\n", WROTE],
    "through another module" => ["#{CRATE}module Stamped\n  include Signed\nend\n[Crate].each { |one| one.include Stamped }\n", WROTE],
    "with nothing written" => ["class Crate\nend\n[Crate].each { |one| one.include Signed }\n", "Crate.new.sealed"],
    "with an attribute writer" => ["class Crate\n  attr_writer :seal\nend\n[Crate].each { |one| one.include Signed }\n", "c = Crate.new; c.seal = \"s\"; c.sealed"],
    "with a write of a list" => ["class Crate\n  def relabel = @seal = [1]\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "with a write in a class above" => ["class Box\n  def relabel = @seal = \"s\"\nend\nclass Crate < Box\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "with a write in a class below" => ["class Crate\nend\nclass Low < Crate\n  def relabel = @seal = \"s\"\nend\n[Crate].each { |one| one.include Signed }\n", "c = Low.new; c.seal; c.relabel; c.sealed"],
    "with a write in another module" => ["module Marked\n  def relabel = @seal = \"s\"\nend\nclass Crate\n  include Marked\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "with instance_variable_set" => ["class Crate\n  def relabel = instance_variable_set(:@seal, \"s\")\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "with a write in define_method" => ["class Crate\n  define_method(:relabel) { @seal = \"s\" }\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "with a write in class_eval of a text" => ["class Crate\n  class_eval \"def relabel = @seal = 's'\"\nend\n[Crate].each { |one| one.include Signed }\n", WROTE],
    "into a class of Ruby's" => ["require \"set\"\nclass Set\n  def relabel = @seal = \"s\"\nend\n[Set].each { |one| one.include Signed }\n", "c = Set.new; c.seal; c.relabel; c.sealed"],
    "into a class of Ruby's, written from a block" => ["require \"set\"\n[Set].each { |one| one.include Signed }\ndef mark(one) = one.instance_eval { @seal = \"s\" }\n", "c = Set.new; c.seal; send(:mark, c); c.sealed"],
    "into Object" => ["Object.include Signed\nclass Crate\n  def relabel = @seal = \"s\"\nend\n", WROTE],
    "into a new class" => ["ROW = Class.new do\n  include Signed\n  def relabel = @seal = \"s\"\nend\n", "c = ROW.new; c.seal; c.relabel; c.sealed"],
    "into a Struct" => ["Crate = Struct.new(:a) do\n  include Signed\n  def relabel = @seal = \"s\"\nend\n", WROTE],
    "extends an object" => ["class Crate\n  def relabel = @seal = \"s\"\nend\ndef mark(one) = one.extend(Signed)\n", "c = Crate.new; send(:mark, c); c.seal; c.relabel; c.sealed"],
    "extends a class that holds its own variable" => ["class Crate\n  def self.relabel = @seal = \"s\"\nend\n[Crate].each { |one| one.extend Signed }\n", "Crate.seal; Crate.relabel; Crate.sealed"],
    "extends a class whose body writes it" => ["class Crate\n  @seal = \"s\"\nend\n[Crate].each { |one| one.extend Signed }\n", "Crate.sealed"]
  }.freeze

  def self.cases
    WAYS.map { |name, (text, expression)| ["mixed in #{name}", SIGNED + text, expression, "Signed#sealed"] }
  end
end
CASES = LateHosts.cases
