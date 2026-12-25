# frozen_string_literal: true

# A module that a class takes in a way the text says only in part: by a name that an ancestor holds, or while the code
# runs. Loud#shout gives Loud's own number unless something stands ahead of it, and Keeps writes a text into @v.
loud = "module Loud\n  def loud = 1\n  def shout = loud\nend\nclass Box\n  def loud = \"w\"\nend\nclass Cup\n  include Loud\nend\n"
late = ->(name, line, ask: "Box.new.shout", more: "") { [name, "#{loud}#{more}class Go\n  def go(klass) = (#{line})\n  def all = Cup.new.shout\nend\n", "Go.new.go(Box); #{ask}", "Loud#shout"] }
shelf = "class Shelf\n  module Keeps\n    def keep = (@v = \"w\")\n  end\nend\n"
till = lambda do |name, body, before: shelf, after: "", ask: "Till.new.tap(&:keep).v", target: "Till#v"|
  [name, "#{before}class Till < Shelf\n#{body}\n  def initialize = @v = 1\n  def v = @v\nend\n#{after}class Go\n  def go = Till.new.v\nend\n", ask, target]
end
CASES = [
  ["right", "#{loud}class Go\n  def all = Cup.new.shout\nend\n", "Cup.new.shout", "Loud#shout"],
  late.("a class handed in", "klass.include(Loud)"),
  late.("sent", "klass.send(:include, Loud)"),
  late.("Object", "Object.include(Loud)"),
  late.("Object, sent", "Object.send(:include, Loud)"),
  late.("Object, opened", "klass", more: "class Object\n  include Loud\nend\n"),
  late.("Object by class_eval", "Object.class_eval { include Loud }"),
  late.("Kernel", "Kernel.include(Loud)", more: "class Later\n  def loud = \"w\"\nend\n", ask: "Class.new { include Kernel; include Loud; def loud = \"w\" }.new.shout"),
  late.("BasicObject", "BasicObject.include(Loud)"),
  late.("the top of main", "TOPLEVEL_BINDING.eval(\"include Loud\")"),
  late.("the class of self", "self.class.include(Loud)", ask: "Go.new.shout", more: "class Go\n  def loud = \"w\"\nend\n"),
  late.("a list of classes", "[Box].each { _1.include(Loud) }"),
  late.("a list in a constant", "KINDS.each { |one| one.include(Loud) }", more: "KINDS = [Box].freeze\n"),
  late.("by a name", "Object.const_get(:Box).include(Loud)"),
  late.("by an object's class", "klass.new.class.include(Loud)"),
  late.("an object", "$box = klass.new.extend(Loud)", ask: "$box.shout"),
  late.("the class itself", "klass.extend(Loud)", more: "class Box\n  def self.loud = \"w\"\nend\n", ask: "Box.shout"),
  late.("the module in a local", "one = Loud; klass.include(one)"),
  late.("the module by name", "klass.include(Object.const_get(\"Loud\"))"),
  late.("the module in a list", "klass.include(*[Loud])"),
  late.("the module by its hook", "Loud.send(:append_features, klass)"),
  late.("a module between", "klass.include(Between)", more: "module Between\n  include Loud\nend\n"),
  late.("a refinement", "klass.include(Loud.dup)", more: ""),
  late.("a method taken over", "klass.define_method(:shout, Loud.instance_method(:shout))"),
  late.("bound", "$said = Loud.instance_method(:shout).bind_call(klass.new.extend(Loud))", ask: "$said"),
  late.("a class by a macro", "Class.new(klass) { include Loud }.then { $made = _1 }", ask: "$made.new.shout"),
  late.("a struct", "$pair = Pair.new(\"w\"); Pair.include(Loud)", more: "Pair = Struct.new(:loud)\n", ask: "$pair.shout"),
  late.("a reader", "klass.include(Loud)", more: "class Box\n  undef_method :loud\n  attr_accessor :loud\nend\n", ask: "Box.new.tap { _1.loud = \"w\" }.shout"),
  late.("a data", "Point.include(Loud)", more: "Point = Data.define(:loud)\n", ask: "Point.new(\"w\").shout"),
  late.("answered for any name", "Any.include(Late)", more: "module Late\n  def shout = loud\nend\nclass Any\n  def method_missing(*) = \"w\"\n  def respond_to_missing?(*) = true\nend\n", ask: "1"),
  till.("the plain name", "  include Keeps"),
  till.("by its class", "  include Till::Keeps"),
  till.("prepended", "  prepend Keeps"),
  till.("opened again", "", after: "class Till\n  include Keeps\nend\n"),
  till.("in class_eval", "", after: "Till.class_eval { include Till::Keeps }\n"),
  till.("in class_eval, a method", "  def self.take = include(Keeps)", after: "Till.take\n"),
  till.("sent", "  send(:include, Keeps)"),
  till.("sent from outside", "", after: "Till.include(Till::Keeps)\n"),
  till.("by a list", "  [Keeps].each { |one| include one }"),
  till.("by const_get", "  include const_get(:Keeps)"),
  till.("under another name", "  Holds = Keeps\n  include Holds"),
  till.("two above", "  include Keeps", before: "#{shelf}class Rack < Shelf\nend\n".sub("class Shelf", "class Base").sub("class Rack < Shelf", "class Shelf < Base")),
  till.("from a mixin", "  include Holds\n  include Keeps", before: "module Holds\n  module Keeps\n    def keep = (@v = \"w\")\n  end\nend\nclass Shelf\nend\n"),
  till.("from a mixin above", "  include Keeps", before: "module Holds\n  module Keeps\n    def keep = (@v = \"w\")\n  end\nend\nclass Shelf\n  include Holds\nend\n"),
  till.("one at the top too", "  include Keeps", before: "module Keeps\n  def keep = nil\nend\n#{shelf}"),
  till.("a class above by its name", "  class Part < Slot\n    def v = @v\n    def initialize = (@v = 1; keep)\n  end", before: "class Shelf\n  class Slot\n    def keep = (@v = \"w\")\n  end\nend\n", ask: "Till::Part.new.v", target: "Till::Part#v"),
  till.("in a nested class", "  class Part\n    include Keeps\n    def v = @v\n    def initialize = (@v = 1; keep)\n  end", ask: "Till::Part.new.v rescue 1", target: "Till::Part#v"),
  till.("in the class's own objects", "  class << self\n    include Keeps\n    def w = (@v = 1; keep; @v)\n    def x = @v\n  end", ask: "Till.w; Till.x", target: "Till.x"),
  till.("extended", "  extend Keeps\n  def self.w = (@v = 1; keep; @v)\n  def self.x = @v", ask: "Till.w; Till.x", target: "Till.x"),
  till.("a made superclass", "  include Keeps", before: "Base = Class.new do\n  const_set(:Keeps, Module.new { def keep = (@v = \"w\") })\nend\nclass Shelf < Base\nend\n"),
  till.("a constant set later", "  include Keeps", before: "module Holds\n  module Keeps\n    def keep = (@v = \"w\")\n  end\nend\nclass Shelf\n  Keeps = Holds::Keeps\nend\n"),
  till.("through another till", "  include Keeps\n  def keep_all = Low.new.v", after: "class Low < Till\n  def v = (keep; super)\nend\n", ask: "Low.new.v")
].freeze
