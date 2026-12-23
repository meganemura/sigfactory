# frozen_string_literal: true

# A method that an alias makes returns what the def it copies returns,
# unless other code may give the name another body.
BOX = "class Box\n  def a = 1\n  alias b a\n  def c = \"s\"\nend\n"
CASES = [
  ["alias", BOX, "Box.new.b", "Box#b"],
  ["alias_method", "class Box\n  def a = 1\n  alias_method :b, :a\nend\n", "Box.new.b", "Box#b"],
  ["alias in a singleton class", "class Box\n  class << self\n    def a = 1\n    alias b a\n  end\nend\n", "Box.b", "Box.b"],
  ["alias of an alias", "class Box\n  def a = 1\n  def c = \"s\"\n  alias a c\n  alias b a\nend\n", "Box.new.b", "Box#b"],
  ["alias above a new def of its name", "class Box\n  def a = 1\n  alias b a\n  def a = \"s\"\nend\n", "Box.new.b", "Box#b"],
  ["alias of a method of the class above", "class Top\n  def a = 1\nend\nclass Box < Top\n  alias b a\nend\n", "Box.new.b", "Box#b"],
  ["alias kept before a wrapper", "class Box\n  def a = 1\n  alias b a\n  def a = b.to_s\nend\n", "Box.new.b", "Box#b"],
  ["alias of a def that gives its argument", "class Box\n  def a(x) = x\n  alias b a\nend\n", "Box.new.b(:x)", "Box#b"],
  ["alias of a def that gives self", "class Box\n  def a = self\n  alias b a\nend\nclass Crate < Box\nend\n", "Crate.new.b", "Box#b"],
  ["def in a class below", "#{BOX}class Crate < Box\n  def b = \"s\"\nend\n", "Crate.new.b", "Box#b"],
  ["alias in a class below", "#{BOX}class Crate < Box\n  alias b c\nend\n", "Crate.new.b", "Box#b"],
  ["copied def below", "#{BOX}class Crate < Box\n  def a = \"s\"\nend\n", "Crate.new.b", "Box#b"],
  ["alias under a condition", "class Box\n  def a = 1\n  def b = \"s\"\n  alias_method :b, :a if $PROGRAM_NAME.empty?\nend\n", "Box.new.b", "Box#b"],
  ["alias_method from outside", "#{BOX}def go = Box.alias_method(:b, :c)\n", "(go; Box.new.b)", "Box#b"],
  ["alias_method by send", "#{BOX}def go = Box.send(:alias_method, :b, :c)\n", "(go; Box.new.b)", "Box#b"],
  ["alias in class_eval", "#{BOX}def go = Box.class_eval { alias b c }\n", "(go; Box.new.b)", "Box#b"],
  ["alias in a string", "#{BOX}def go = Box.class_eval(\"alias b c\")\n", "(go; Box.new.b)", "Box#b"],
  ["alias in a method", "#{BOX}class Box\n  def self.go = alias_method(:b, :c)\nend\n", "(Box.go; Box.new.b)", "Box#b"],
  ["alias in a singleton class of an object", "#{BOX}def made = Box.new.tap { |box| class << box; alias b c; end }\n", "made.b", "Box#b"],
  ["def of the name later", "#{BOX}def go = Box.class_eval { def b = \"s\" }\n", "(go; Box.new.b)", "Box#b"],
  ["define_method of the name later", "#{BOX}def go = Box.define_method(:b) { \"s\" }\n", "(go; Box.new.b)", "Box#b"],
  ["define_method of the copied name above", "class Box\n  def a = 1\n  define_method(:a) { \"s\" }\n  alias b a\nend\n", "Box.new.b", "Box#b"],
  ["attr_reader of the name later", "#{BOX}def go = Box.attr_reader(:b)\n", "(go; Box.new.b)", "Box#b"],
  ["undef of the name", "class Top\n  def b = \"s\"\nend\nclass Box < Top\n  def a = 1\n  alias b a\nend\ndef go = Box.remove_method(:b)\n", "(go; Box.new.b)", "Box#b"],
  ["module prepended later", "#{BOX}module Over\n  def b = \"s\"\nend\ndef go = Box.prepend(Over)\n", "(go; Box.new.b)", "Box#b"],
  ["module prepended before the alias", "module Over\n  def a = \"s\"\nend\nclass Box\n  prepend Over\n  def a = 1\n  alias b a\nend\n", "Box.new.b", "Box#b"],
  ["object extended", "#{BOX}module Over\n  def b = \"s\"\nend\ndef made = Box.new.extend(Over)\n", "made.b", "Box#b"],
  ["class under another name", "#{BOX}Other = Box\nclass Other\n  def b = \"s\"\nend\n", "Box.new.b", "Box#b"],
  ["singleton def", "#{BOX}def made = Box.new.tap { |box| def box.b = \"s\" }\n", "made.b", "Box#b"],
  ["called above the alias", "class Top\n  def b = \"s\"\nend\nclass Box < Top\n  def a = 1\n  SEEN = new.b\n  alias b a\nend\n", "Box::SEEN", "Box#b"],
  ["called above the alias_method", "class Top\n  def b = \"s\"\nend\nclass Box < Top\n  def a = 1\n  SEEN = new.b\n  alias_method :b, :a\nend\n", "Box::SEEN", "Box#b"]
].freeze
