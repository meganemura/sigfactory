# frozen_string_literal: true

# A module that a text mixes in under the name an ancestor of the class holds, or
# that it finds by a name at run time. Keeps writes a String to the variable, and
# Box answers `loud` with one ahead of Loud.
shelf = "class Shelf\n  module Keeps\n    def keep = (@v = \"w\")\n  end\nend\n"
till = ->(name, after) { [name, "#{shelf}class Till < Shelf\n  def initialize = @v = 1\n  def v = @v\nend\n#{after}\nclass Go\n  def go = Till.new.v\nend\n", "Till.new.tap(&:keep).v", "Till#v"] }
HELD = [
  till.("by its full name", "Till.include(Shelf::Keeps)"), till.("by the name an ancestor holds", "Till.include(Till::Keeps)"), till.("in class_eval", "Till.class_eval { include Shelf::Keeps }"), till.("in class_eval, by the name an ancestor holds", "Till.class_eval { include Till::Keeps }"),
  till.("from self", "Till.class_exec { include self::Keeps }"), till.("by const_get", "Till.class_eval do\n  include const_get(:Keeps)\nend"),
  till.("sent", "Till.send(:include, Till::Keeps)"), till.("in a block", "Till.then { _1.include(Till::Keeps) }")
].freeze

loud = "module Loud\n  def loud = 1\n  def shout = loud\nend\nclass Box\n  def loud = \"w\"\nend\nclass Cup\n  include Loud\nend\n"
late = ->(name, line, more: "") { [name, "#{loud}#{more}class Go\n  def go(klass) = (#{line})\n  def all = Cup.new.shout\nend\n", "Go.new.go(Box); Box.new.shout", "Loud#shout"] }
FOUND = [
  late.("handed a class", "klass.include(Loud)"), late.("found by a string", "klass.include(Object.const_get(\"Loud\"))"), late.("found by a symbol", "klass.include(Object.const_get(:Loud))"), late.("found from another class", "klass.include(Go.const_get(:Loud))"),
  late.("found by a method's name", "klass.include(Object.const_get(name_of))", more: "class Go\n  def name_of = \"Loud\"\nend\n"), late.("found and sent", "klass.send(:include, Object.const_get(\"Loud\"))"),
  late.("given by a method", "klass.include(mod_of)", more: "class Go\n  def mod_of = Loud\nend\n"), late.("found in a block", "klass.include(\"Loud\".then { Object.const_get(_1) })"),
  late.("a name in two parts", "klass.include(Object.const_get(\"Lo\" + \"ud\"))"), late.("from the ancestors", "klass.include(Cup.ancestors[1])"), late.("from the modules of a class", "klass.include(*Cup.included_modules.first(1))")
].freeze

CASES = (HELD + FOUND).freeze
