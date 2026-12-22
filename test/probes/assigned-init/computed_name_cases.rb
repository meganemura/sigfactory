# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A call by a name can build an object behind initialize, or put another initialize in front of the
# one that writes. A name the text spells is the call it makes. The other cases try each place where
# a computed name is taken to be harmless: a parameter whose callers spell it, a block Ruby runs on
# the object, and an object that is no class.
SKIP = "module Skip\n  def initialize; end\nend\n"
BOX = "class Box\n  def initialize\n    @x = 1\n  end\n  def x = @x\nend\n"
T = "::Box#x"
def self.link(body, box: BOX, more: "") = "#{box}#{more}class Link\n#{body}end\n"
CASES = [
  ["CN1 send of a literal prepend", "#{BOX}#{SKIP}Box.send(:prepend, Skip)\n", "Box.new.x", T],
  ["CN2 a method object of prepend", "#{BOX}#{SKIP}[Skip].each(&Box.method(:prepend))\n", "Box.new.x", T],
  ["CN3 send of define_method on initialize", "#{BOX}Box.send(:define_method, :initialize) { }\n", "Box.new.x", T],
  ["CN4 send of remove_method", "#{BOX}Box.send(:remove_method, :initialize)\n", "Box.new.x", T],
  ["CN5 send of alias_method on initialize", "#{BOX}Box.send(:alias_method, :initialize, :x)\n", "Box.new.x", T],
  ["CN6 a send of a send", "#{BOX}#{SKIP}Box.send(:public_send, :prepend, Skip)\n", "Box.new.x", T],
  ["CN7 a new class derived with its own initialize", link("  def make = Class.new(Box) { def initialize; end }.new\n"), "Link.new.make.x", T],
  ["CN8 a derived class named by a constant", "#{BOX}Kid = Class.new(Box) do\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN9 a derived class named, then opened", "#{BOX}Kid = Class.new(Box)\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN10 a derived class with an alias of initialize", "#{BOX}Kid = Class.new(Box) do\n  alias_method :initialize, :x\nend\n", "Kid.new.x", T],
  ["CN11 prepend by a symbol's to_proc", link("  def go(to, what) = [to, what].reduce(&:prepend)\n", more: SKIP), "Link.new.go(Box, Skip); Box.new.x", T],
  ["CN12 prepend by reduce", link("  def go(to, what) = [to, what].reduce(:prepend)\n", more: SKIP), "Link.new.go(Box, Skip); Box.new.x", T],
  ["CN13 a class method's name from callers and from outside", link("  def self.go(on, name) = on.send(name)\n  def self.all = go(Box, :new)\n"), "Link.go(Box, [\"al\", \"locate\"].join).x", T],
  ["CN14 a computed send with an argument empties the object", "#{BOX}class Box\n  def fill(name, key) = send(name, key)\nend\n",
   "b = Box.new; b.fill([\"remove_instance\", \"variable\"].join(\"_\"), :@x); b.x", T],
  ["CN15 the same through a splat", "#{BOX}class Box\n  def fill(*all) = send(*all)\nend\n", "b = Box.new; b.fill([\"remove_instance\", \"variable\"].join(\"_\"), :@x); b.x", T],
  ["CN16 a method object of a computed name", "#{BOX}class Box\n  def handle(name) = method(name)\nend\n",
   "b = Box.new; b.handle([\"remove_instance\", \"variable\"].join(\"_\")).call(:@x); b.x", T],
  ["CN17 an interpolated name with a neutral end", "#{BOX}class Box\n  attr_writer :y\n  def fill(key, value) = send(\"\#{key}=\", value)\nend\n", "b = Box.new; b.fill(\"y\", 1); b.x", T],
  ["CN18 an interpolated name that can still be the dangerous one", "#{BOX}class Box\n  def fill(key, value) = send(\"\#{key}variable\", value)\nend\n",
   "b = Box.new; b.fill(\"remove_instance_\", :@x); b.x", T],
  ["CN19 a block of an array whose each runs it on a class", "#{BOX}class Array\n  def each(&) = first.instance_exec(first, &)\nend\nclass Link\n  def go(name)\n    [Box].each { return send(name) }\n  end\nend\n",
   "Link.new.go([\"al\", \"locate\"].join).x", T],
  ["CN20 a list that is no array", "#{BOX}class Lot\n  def each(&) = Box.instance_exec(Box, &)\nend\nclass Link\n  def go(name)\n    list = []\n    list = Lot.new\n    list.each { return send(name) }\n  end\nend\n",
   "Link.new.go([\"al\", \"locate\"].join).x", T],
  ["CN21 an allocated object with an ago of its own", "#{BOX}class Box\n  def ago = self\nend\nclass Link\n  def go(on, name) = on.public_send(name).ago\nend\n", "Link.new.go(Box, [\"al\", \"locate\"].join).x", T],
  ["CN22 an ago through method_missing", "#{BOX}class Box\n  def method_missing(name) = self\n  def respond_to_missing?(*) = true\nend\nclass Link\n  def go(on, name) = on.public_send(name).ago\nend\n",
   "Link.new.go(Box, [\"al\", \"locate\"].join).x", T],
  ["CN23 a fresh class with a class above it", link("  def make = Class.new(Box).include(Skip).prepend(Skip).new\n", more: SKIP), "Link.new.make.x", T],
  ["CN24 a mixin of an app's own Class", "#{BOX}#{SKIP}module Shop\n  class Class\n    def self.new = Box\n  end\n  def self.go = Class.new.prepend(Skip)\nend\n", "Shop.go; Box.new.x", T],
  ["CN25 a module made and named, then mixed in", "#{BOX}Mod = Module.new do\n  def initialize; end\nend\nclass Box\n  prepend Mod\nend\n", "Box.new.x", T],
  ["CN26 a module made, named, and opened", "Mod = Module.new do\n  def self.included(base) = base.prepend(self)\nend\nmodule Mod\n  def initialize; end\nend\n#{BOX}class Box\n  include Mod\nend\n", "Box.new.x", T],
  ["CN27 the singleton class of a class in its own body", "#{BOX}module Alt\n  def new = allocate\nend\nclass Box\n  class << self\n    include Alt\n  end\nend\n", "Box.new.x", T],
  ["CN29 a new class given its block", link("  def make(&body) = Class.new(Box, &body).new\n"), "Link.new.make { define_method(:initialize) { } }.x", T],
  ["CN30 a derived class under a path, then opened", "#{BOX}module Lot; end\nLot::Kid = Class.new(Box)\nclass Lot::Kid\n  def initialize; end\nend\n", "Lot::Kid.new.x", T],
  ["CN31 a derived class set by ||=, then opened", "#{BOX}Kid ||= Class.new(Box)\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN32 a derived class among several, then opened", "#{BOX}Kid, SIZE = Class.new(Box), 1\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN33 a derived class by const_set, then opened", "#{BOX}Object.const_set(:Kid, Class.new(Box))\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN34 a derived class through a local, then opened", "#{BOX}kid = Class.new(Box)\nKid = kid\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN35 a copy of the class, then opened", "#{BOX}Kid = Box.dup\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN36 another name of the class, then opened", "#{BOX}Kid = Box\nclass Kid\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN37 an array with an each of its own", "#{BOX}class Link\n  def go(name)\n    list = [Box]\n    def list.each(&block) = first.instance_exec(&block)\n    list.each { return send(name) }\n  end\nend\n",
   "Link.new.go([\"al\", \"locate\"].join).x", T],
  ["CN38 a send in a method of every object", "#{BOX}class Object\n  def make(name) = send(name)\nend\n", "Box.make([\"al\", \"locate\"].join).x", T],
  ["CN39 a send in a method of every module", "#{BOX}class Module\n  def make(name) = send(name)\nend\n", "Box.make([\"al\", \"locate\"].join).x", T],
  ["CN40 a send in a method of BasicObject", "#{BOX}class BasicObject\n  def make(name) = __send__(name)\nend\n", "Box.make([\"al\", \"locate\"].join).x", T],
  ["CN41 a new class by another name of Class", "#{BOX}Maker = Class\nKid = Maker.new(Box) { def initialize; end }\n", "Kid.new.x", T],
  ["CN42 a new class by send of new", "#{BOX}Kid = Class.send(:new, Box) { def initialize; end }\n", "Kid.new.x", T],
  ["CN43 a derived class reopened by class_eval", "#{BOX}Kid = Class.new(Box)\nKid.class_eval do\n  def initialize; end\nend\n", "Kid.new.x", T],
  ["CN44 a derived class given an initialize", "#{BOX}Kid = Class.new(Box)\nKid.define_method(:initialize) { }\n", "Kid.new.x", T],
  ["CN45 a new class by the class of a class", "#{BOX}Kid = Box.class.new(Box) { def initialize; end }\n", "Kid.new.x", T],
  ["CN46 the receiver of the error of ago", link("  def go(on, name)\n    on.public_send(name).ago\n  rescue NoMethodError => e\n    e.receiver\n  end\n"), "Link.new.go(Box, [\"al\", \"locate\"].join).x", T],
  ["CN28 control: a send by a computed name on self", "#{BOX}class Box\n  def show(name) = send(name)\nend\n", "b = Box.new; b.show(\"x\"); b.x", T]
].freeze
