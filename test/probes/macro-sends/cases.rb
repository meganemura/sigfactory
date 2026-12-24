# frozen_string_literal: true

# A macro that makes methods which run others by the names it is given. They
# run on the objects of the classes that have the macro, so a parameter there
# stays untyped, and one of a class that has it not keeps its type.
SEND = "fields.each { |field| define_method(\"\#{field}_x\") { |**all| send(field, **all) } }"
module_ = ->(body = SEND, head = "*fields") { "module Priced\n  def self.included(base) = base.extend(ClassMethods)\n  module ClassMethods\n    def priced(#{head})\n      #{body}\n    end\n  end\nend\n" }
own = ->(body = SEND, name = "Shelf", head = "*fields") { "class #{name}\n  def self.priced(#{head})\n    #{body}\n  end\nend\n" }
fill = ->(name, more = "") { "class #{name}\n#{more}  def run = fill(\"a\")\n  def title = @title\n  private def fill(item) = @title = item\nend\n" }
go = "c = Crate.new; c.run; c.fill_x(k: 1); c.title"
other = "class Other\n  def go(c) = c.%s\nend\n"
CASES = [
  ["another class", module_.() + "class Box\n  include Priced\n  priced :size\n  def size = 1\nend\n" + fill.("Crate"), "c = Crate.new; c.run; c.title", "Crate#title"],
  ["a class that includes it", module_.() + fill.("Crate", "  include Priced\n  priced :fill\n"), go, "Crate#title"],
  ["a class below one that includes it", module_.() + "class Base\n  include Priced\nend\n" + fill.("Crate < Base", "  priced :fill\n"), go, "Crate#title"],
  ["a class above one that includes it", module_.() + fill.("Base") + "class Crate < Base\n  include Priced\n  priced :fill\nend\n", go, "Base#title"],
  ["a module of a class that includes it", module_.() + fill.("Fills").sub("class", "module") + "class Crate\n  include Fills\n  include Priced\n  priced :fill\nend\n", go, "Fills#title"],
  ["a class that extends its class methods", module_.() + fill.("Crate", "  extend Priced::ClassMethods\n  priced :fill\n"), go, "Crate#title"],
  ["a class below one with the macro", own.() + fill.("Crate < Shelf", "  priced :fill\n"), go, "Crate#title"],
  ["a class beside one with the macro", own.() + "class Box < Shelf\n  priced :size\n  def size = 1\nend\n" + fill.("Crate"), "c = Crate.new; c.run; c.title", "Crate#title"],
  ["the class with the macro", own.(SEND, "Crate").sub(/end\n\z/, "") + fill.("Crate").sub("class Crate\n", "").sub(/end\n\z/, "") + "  priced :fill\nend\n", go, "Crate#title"],
  ["straight in the class", fill.("Crate", "  [:fill].each { |field| define_method(:fill_x) { |**all| send(field, **all) } }\n"), go, "Crate#title"],
  ["straight in another class", "class Box\n  [:size].each { |field| define_method(:size_x) { send(field, 1) } }\n  def size(n) = n\nend\n" + fill.("Crate"), "c = Crate.new; c.run; c.title", "Crate#title"],
  ["it makes the method on another class", own.("fields.each { |field| Crate.define_method(\"\#{field}_x\") { |**all| send(field, **all) } }") + fill.("Crate") + "Shelf.priced(:fill)\n", go, "Crate#title"],
  ["it runs define_method on another class", own.("Crate.class_eval { fields.each { |field| define_method(\"\#{field}_x\") { |**all| send(field, **all) } } }") + fill.("Crate") + "Shelf.priced(:fill)\n", go, "Crate#title"],
  ["a list of the app's own runs the block", "class Pile\n  def each(&) = Crate.class_exec(:fill, &)\nend\n" + own.("pile.each { |field| define_method(\"\#{field}_x\") { |**all| send(field, **all) } }", "Shelf", "pile") + fill.("Crate") + "Shelf.priced(Pile.new)\n", go, "Crate#title"],
  ["the rest is written again", "class Pile\n  def each(&) = Crate.class_exec(:fill, &)\nend\n" + own.("fields = Pile.new\n    #{SEND}") + fill.("Crate") + "Shelf.priced(:size)\n", go, "Crate#title"],
  ["the method runs a block on another object", own.("fields.each { |field| define_method(\"\#{field}_x\") { |c, **all| c.instance_exec { send(field, **all) } } }") + fill.("Crate") + "Shelf.priced(:fill)\n", "c = Crate.new; c.run; Shelf.new.fill_x(c, k: 1); c.title", "Crate#title"],
  ["the method hands out a lambda", own.("fields.each { |field| define_method(\"\#{field}_x\") { -> { send(field, **{ k: 1 }) } } }") + fill.("Crate") + "Shelf.priced(:fill)\n", "c = Crate.new; c.run; c.instance_exec(&Shelf.new.fill_x); c.title", "Crate#title"],
  ["the method hands a block on", own.("fields.each { |field| define_method(\"\#{field}_x\") { |c| Other.new.go(c) { send(field, **{ k: 1 }) } } }") + format(other.sub("(c)", "(c, &)"), "instance_exec(&)") + fill.("Crate") + "Shelf.priced(:fill)\n", "c = Crate.new; c.run; Shelf.new.fill_x(c); c.title", "Crate#title"],
  ["the method sends to another object", own.("fields.each { |field| define_method(\"\#{field}_x\") { |c| c.send(field, **{ k: 1 }) } }") + fill.("Crate") + "Shelf.priced(:fill)\n", "c = Crate.new; c.run; Shelf.new.fill_x(c); c.title", "Crate#title"],
  ["a builder of modules", "class Maker < Module\n  def initialize(field) = define_method(:fill_x) { |**all| send(field, **all) }\nend\n" + fill.("Crate", "  include Maker.new(:fill)\n"), go, "Crate#title"],
  ["a module that a builder of modules has", "module Makes\n  module ClassMethods\n    def priced(field) = define_method(:fill_x) { |**all| send(field, **all) }\n  end\nend\nclass Maker < Module\n  include Makes::ClassMethods\n  def initialize(field) = priced(field)\nend\n" + fill.("Crate", "  include Maker.new(:fill)\n"), go, "Crate#title"],
  ["its class methods put on a class as it runs", module_.() + fill.("Crate") + "class Late\n  def self.run(c) = c.extend(Priced::ClassMethods)\nend\n", "Late.run(Crate); Crate.priced(:fill); #{go}", "Crate#title"]
].freeze
