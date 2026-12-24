# frozen_string_literal: true

# A module that a send, a block, or a concern mixes into what no text names: the names it brings, and which
# module the constant gives. Every form but the first puts another `title` in front. In the form of bin/probe.
CRATE = "class Crate\n  def title = \"a\"\n  def size = 1\nend\n"
FRONT = "module Front\n  def size = 2\nend\nmodule Loud\n  def title = 1\nend\n"
c = ->(name, text) { [name, "#{CRATE}#{FRONT}#{text}", "Crate.new.title", "Crate#title"] }
CASES = [
  c.("right", "[Crate].first.send(:prepend, Front)\n"),
  c.("a hook that defines", "module Front\n  def self.prepended(base) = base.define_method(:title) { 1 }\nend\n[Crate].first.send(:prepend, Front)\n"),
  c.("a hook that defines in a list", "module Front\n  def self.prepended(base) = %w[title].each { |n| base.define_method(n) { 1 } }\nend\n[Crate].first.send(:prepend, Front)\n"),
  c.("a hook that mixes", "module Front\n  def self.prepended(base) = base.prepend(Loud)\nend\n[Crate].first.send(:prepend, Front)\n"),
  c.("a hook of the module in place", "[Crate].first.prepend(Module.new { def size = 2\n  private def x = 1\n})\n[Crate].first.send(:prepend, Module.new.tap { |m| m.define_method(:title) { 1 } })\n"),
  c.("the module named first", "made = Module.new { def size = 2 }\nmade.define_method(:title) { 1 }\n[Crate].first.send(:prepend, made)\n"),
  c.("a constant that is another", "Other = Loud\n[Crate].first.send(:prepend, Other)\n"),
  c.("a constant set by a name", "Object.const_set(:Other, Loud)\n[Crate].first.send(:prepend, Other)\n"),
  c.("a constant of a module inside", "module Kept\n  Front = Loud\n  def self.go(k) = k.send(:prepend, Front)\nend\nKept.go(Crate)\n"),
  c.("a constant of a module inside, by a module", "module Kept\n  module Front\n    def title = 1\n  end\n  def self.go(k) = k.send(:prepend, Front)\nend\nKept.go(Crate)\n"),
  c.("a constant that the superclass has", "class Base\n  Front = Loud\nend\nclass Kept < Base\n  def self.go(k) = k.send(:prepend, Front)\nend\nKept.go(Crate)\n"),
  c.("a constant that an included module has", "module Has\n  Front = Loud\nend\nmodule Kept\n  include Has\n  def self.go(k) = k.send(:prepend, Front)\nend\nKept.go(Crate)\n"),
  c.("a constant that an extended module has", "module Has\n  Front = Loud\nend\nmodule Kept\n  class << self\n    include Has\n    def go(k) = k.send(:prepend, Front)\n  end\nend\nKept.go(Crate)\n"),
  c.("a constant set later in a module", "module Kept\n  def self.go(k) = k.send(:prepend, Front)\nend\nKept.const_set(:Front, Loud)\nKept.go(Crate)\n"),
  c.("a constant by const_missing", "module Kept\n  def self.const_missing(_) = Loud\n  def self.go(k) = k.send(:prepend, Fronts)\nend\nKept.go(Crate)\n"),
  c.("several modules", "[Crate].first.send(:prepend, Front, Loud)\n"),
  c.("a splat", "[Crate].first.send(:prepend, *[Front, Loud])\n"),
  c.("a name in parentheses", "[Crate].first.send((:prepend), Loud)\n"),
  c.("a text for the name", "[Crate].first.send(\"prepend\", Loud)\n"),
  c.("__send__", "[Crate].first.__send__(:prepend, Loud)\n"),
  c.("a safe send", "[Crate].first&.send(:prepend, Loud)\n"),
  c.("a choice of one name", "[Crate].first.send(Loud ? :prepend : :prepend, Loud)\n"),
  c.("prepend_features", "Loud.send(:prepend_features, [Crate].first)\n"),
  c.("a block of the class", "[Crate].first.class_eval { prepend Loud }\n"),
  c.("a block of the class, a send", "[Crate].first.class_eval { send(:prepend, Loud) }\n"),
  c.("a block with a module in place", "[Crate].first.class_eval { prepend(Module.new { def title = 1 }) }\n"),
  c.("a list of blocks", "[Crate].each { |k| k.class_exec(Loud) { |m| prepend m } }\n"),
  c.("a list handed to each", "[Loud].each { |m| [Crate].first.send(:prepend, m) }\n"),
  c.("a module that mixes one later", "[Crate].first.send(:prepend, Front)\nFront.send(:include, Loud)\nCrate.send(:prepend, Front.dup)\n"),
  c.("a module written in place, with one in it", "[Crate].first.send(:prepend, Module.new { include Loud })\n"),
  c.("a module written in place, an attribute", "[Crate].first.send(:prepend, Module.new { attr_reader :title })\n").then { |n, t, x, m| [n, t, x, m] },
  c.("a module written in place, an alias", "[Crate].first.send(:prepend, Module.new { def size = 1\n  alias title size })\n"),
  c.("a module written in place, a def in a def", "[Crate].first.send(:prepend, Module.new { def size\n  self.class.define_method(:title) { 1 }\n  1\nend })\nCrate.new.size\n"),
  c.("a module written in place, a condition", "[Crate].first.send(:prepend, Module.new { def title = 1 if Loud })\n"),
  c.("a module written in place by a class below", "class Mods < Module\n  def initialize = define_method(:title) { 1 }\nend\n[Crate].first.send(:prepend, Mods.new)\n"),
  c.("refined", "module Front\n  define_method(:title) { 1 }\nend\n[Crate].first.send(:prepend, Front)\n"),
  c.("a module opened by its class_eval", "Front.class_eval { def title = 1 }\n[Crate].first.send(:prepend, Front)\n"),
  c.("a module opened by a string", "Front.class_eval(\"def title = 1\")\n[Crate].first.send(:prepend, Front)\n"),
  c.("one object", "one = Crate.new\none.send(:extend, Loud)\nONE = one\n").then { |n, t, _, m| [n, t, "ONE.title", m] },
  c.("one object, in place", "one = Crate.new\none.extend(Module.new { def title = 1 })\nONE = one\n").then { |n, t, _, m| [n, t, "ONE.title", m] },
  c.("an inherited hook", "class Crate\n  def self.inherited(k) = k.send(:include, Loud)\nend\nclass Low < Crate\nend\n").then { |n, t, _, m| [n, t.sub("k.send(:include", "k.send(:prepend"), "Low.new.title", m] }
].freeze
