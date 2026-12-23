# frozen_string_literal: true

# A module mixed into a class that the text makes in place with nothing
# above it. The class is below no class of the project, so a class's own
# method keeps its type, and only a module or Object itself loses it. A
# module's own object is no object of such a class either.
LOUD = "module Loud\n  def title = :loud\nend\n"
CASES = [
  ["a class beside it keeps its type", "#{LOUD}class Card\n  def title = 1\nend\nclass Shelf\n  def go = Class.new.include(Loud).new.title\nend\n", "Card.new.title", "::Card#title"],
  ["a module beside it on the same object", "#{LOUD}module Plain\n  def title = 1\nend\nclass Shelf\n  def go = Class.new.include(Plain).include(Loud).new.title\nend\n", "Class.new.include(Plain).include(Loud).new.title", "::Plain#title"],
  ["a module above the one mixed in", "module Plain\n  def title = 1\n  def label = title\nend\nmodule Loud\n  include Plain\n  def title = :loud\nend\nclass Shelf\n  def go = Class.new.include(Loud).new.label\nend\n", "Shelf.new.go", "::Plain#label"],
  ["Object itself", "#{LOUD}class Object\n  def title = 1\n  def label = title\nend\nclass Shelf\n  def go = Class.new.include(Loud).new.label\nend\n", "Shelf.new.go", "::Object#label"],
  ["a class above the made one", "#{LOUD}class Card\n  def title = 1\nend\nclass Shelf\n  def go = Class.new(Card).include(Loud).new.title\nend\n", "Shelf.new.go", "::Card#title"],
  ["two modules at once", "#{LOUD}module Plain\n  def title = 1\nend\nclass Shelf\n  def go = Class.new.include(Loud, Plain).new.title\nend\n", "Shelf.new.go", "::Shelf#go"],
  ["a class of the project's own named Class", "#{LOUD}class Card\n  def title = 1\nend\nmodule School\n  class Class\n    def self.new = Card\n  end\n  def self.go = Class.new.include(Loud).new.title\nend\n", "School.go", "::Card#title"],
  ["the module's own object", "module Rates\n  def self.day = 1\n  def day = :other\nend\nclass Card\n  def day = :card\n  def label = Rates.day\nend\nclass Shelf\n  def go = Class.new.include(Rates).new\nend\n", "Card.new.label", "::Card#label"],
  ["the module's own object, extended by another", "#{LOUD}module Rates\n  def self.label = title\n  def self.title = 1\nend\nclass Shelf\n  def go\n    Class.new.include(Rates).new\n    Rates.singleton_class.prepend(Loud)\n    Rates.label\n  end\nend\n", "Shelf.new.go", "::Rates.label"],
  ["the library's object where a library's module is mixed in", "require \"shellwords\"\nclass Card\n  def escape(text) = text.size\n  def label = Shellwords.escape(\"a b\")\nend\nclass Shelf\n  def go = Class.new.include(Shellwords).new\nend\n", "Card.new.label", "::Card#label"]
].freeze
