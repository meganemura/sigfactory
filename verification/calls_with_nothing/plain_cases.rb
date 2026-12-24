# frozen_string_literal: true

# Core's rules G1, G2, G6, G8, G9, and G10 in plain projects, in the form of
# bin/probe. A name that starts with "right" is a control, which should have a
# type. "odd" stands for a value that the written type must hold.
desk = ->(def_, more, call: "held(1)", top: "", after: "") { "#{top}class Desk\n  def go = #{call}\n  #{more}\n  private\n  def #{def_}\nend\n#{after}" }
item = "held(item = 2) = item"
nothing = lambda do |way, value = "Desk.new.poke(%w[he ld].join.to_sym)", takes: item, call: "held(1)", target: nil, top: "", after: ""|
  [desk.(takes, "def poke(way, odd = \"x\") = #{way}", call:, top:, after:), value, target || "Desk#held(#{takes[/\((?:\*\*?|&)?(\w+)/, 1]})"]
end
FORMS = {
  # G10: a call by a computed name.
  "right, no call by a name" => nothing.("1", "Desk.new.go"),
  "right, a send of nothing" => nothing.("send(way)"),
  "right, a send of nothing on another" => nothing.("Desk.new.__send__(way)"),
  "right, a fold of nothing" => nothing.("[Desk.new].map { _1.send(way) }"),
  "a send of a splat that is empty" => nothing.("send(way, *[])"),
  "a send of a splat" => nothing.("send(way, *[odd])"),
  "a send of a splat that holds the name" => nothing.("send(*[way, odd])"),
  "a send of a splat that holds the name, on another" => nothing.("Desk.new.send(*[way, odd])"),
  "a send of keywords" => nothing.("send(way, **{ one: odd })"),
  "a send of keywords on another" => nothing.("Desk.new.send(way, **{ one: odd })"),
  "a send of everything" => [desk.(item, "def poke(way, ...) = send(way, ...)"), "Desk.new.poke(:held, \"x\")", "Desk#held(item)"],
  "a send of everything, the name too" => [desk.(item, "def poke(...) = send(...)"), "Desk.new.poke(%w[he ld].join, \"x\")", "Desk#held(item)"],
  "a send of an anonymous rest" => [desk.(item, "def poke(*) = send(*)"), "Desk.new.poke(%w[he ld].join, \"x\")", "Desk#held(item)"],
  "a method object made by a computed name" => nothing.("method(way).call(odd)"),
  "a method object, to_proc" => nothing.("[odd].map(&method(way)).first"),
  "a method object, bound later" => nothing.("Desk.instance_method(way).bind_call(self, odd)"),
  "a method object, curried" => nothing.("method(way).to_proc.curry(1)[odd]"),
  "a block of a symbol, with one more" => nothing.("[[Desk.new, odd]].each_entry { |one, two| return [one].each_with_object(two).map(&way).first }"),
  "a fold by a symbol" => nothing.("[self, odd].inject(way)", takes: "held(item = 2) = item"),
  "a fold by a symbol as a block" => nothing.("[self, odd].inject(&way)"),
  "a fold by a symbol with a start" => nothing.("[odd].reduce(self, way)"),
  "a send that sends" => nothing.("send(%w[se nd].join, way, odd)"),
  "an enumerator with one more" => nothing.("to_enum(way, odd).each {}"),
  "an enumerator with nothing, a value to each" => nothing.("to_enum(way).each(odd) {}"),
  "an enumerator of another with a value to each" => nothing.("Desk.new.enum_for(way).each(odd)"),
  "an enumerator held, a value to each" => nothing.("(walk = to_enum(way); walk.each(odd))"),
  "a public_send that sends" => nothing.("public_send(%w[instance_ exec].join, odd) { |one| held(one) }"),
  "a send that takes a block which hands a value" => nothing.("send(way) { |one| held(odd) }"),
  "a block to a send of nothing that runs on another" => nothing.("Desk.new.send(%w[instance_ eval].join) { held(\"x\") }"),
  "a send of nothing to an alias" => [desk.("held(item = 2) = item\n  alias kept held", "def poke(way, odd = \"x\") = method(:kept).call(odd)"), "Desk.new.poke(1)", "Desk#held(item)"],
  "a send of nothing to a method that hands on" => [desk.(item, "def poke(way) = send(way)\n  def far(one = \"x\") = held(one)"), "Desk.new.poke(:far)", "Desk#held(item)"],
  "a send of nothing, a default from a method below" => [desk.("held(item = pick) = item\n  def pick = 1", "def poke(way) = send(way)", after: "class Low < Desk\n  private def pick = \"x\"\nend\n"), "Low.new.poke(:held)", "Desk#held(item)"],
  "a send of nothing, a default that another way replaces" => [desk.("held(item = 2) = item", "def poke(way) = send(way)", after: "class Low < Desk\n  private def held(item = \"x\") = super\nend\n"), "Low.new.poke(:held)", "Desk#held(item)"],
  "a send of nothing, a default of a list" => nothing.("send(way)", takes: "held(item = []) = item"),
  "a send of nothing, a keyword" => nothing.("send(way)", takes: "held(item: \"x\") = item", call: "held(item: 1)"),
  "a send of nothing, a keyword from another" => nothing.("send(way)", takes: "held(one = \"x\", item: one) = item", call: "held(item: 1)", target: "Desk#held(item)"),
  "a send of nothing, a rest" => nothing.("send(way)", takes: "held(*item) = item.first"),
  "a send of nothing, a rest of keywords" => nothing.("send(way)", takes: "held(**item) = item[:a]", call: "held(a: 1)"),
  "a new by a computed name" => ["class Desk\n  attr_reader :item\n  def initialize(item = \"x\") = @item = item\nend\nclass Maker\n  def go = Desk.new(1)\n  def poke(way) = Desk.send(way)\nend\n", "Maker.new.poke(:new).item", "Desk#item"],
  "a new by a computed name, one value" => ["class Desk\n  attr_reader :item\n  def initialize(item = 2) = @item = item\nend\nclass Maker\n  def go = Desk.new(1)\n  def poke(way, one) = Desk.send(way, one)\nend\n", "Maker.new.poke(:new, \"x\").item", "Desk#item"],
  "a method that defines by a computed name" => nothing.("Desk.define_method(:far, Desk.instance_method(way)) && far(odd)"),
  "a thread by a computed name" => nothing.("Thread.new(self, odd, &way).value"),
  "a hook by a computed name" => nothing.("tap { Hash.new(&method(way))[odd] }"),
  # G1: a list or a hash that the call writes out.
  "right, a list" => [desk.("held(item) = [item].first", "def poke(any) = held([any])"), "[1]", "Desk#held(item)"],
  "right, a hash" => [desk.("held(item) = [item].first", "", call: "held({ a: 1 })"), "{ a: 1 }", "Desk#held(item)"],
  "a list beside another class" => [desk.("held(item) = [item].first", "def poke(any) = held([any])", call: "held(\"a\")"), "\"a\"", "Desk#held(item)"],
  "a list beside a call that no text types" => [desk.("held(item) = [item].first", "def poke(any) = held(any)", call: "held([@one])"), "\"a\"", "Desk#held(item)"],
  "a hash of keywords" => [desk.("held(item) = [item].first", "", call: "held(a: @one)"), "{ a: 1 }", "Desk#held(item)"],
  "a hash of keywords into a default" => [desk.("held(item = nil) = item", "", call: "held(a: @one)"), "nil", "Desk#held(item)"],
  "keywords that are splatted and empty" => [desk.("held(item = nil) = item", "def poke(all) = held(**all)", call: "held(a: @one)"), "Desk.new.poke({})", "Desk#held(item)"],
  "a self in a block on another" => [desk.("held(item) = [item].first", "def poke(other) = (me = self; other.instance_eval { me.send(:held, self) })", call: "held(self)"), "Desk.new.poke(\"x\")", "Desk#held(item)"],
  "a self that a method hands on" => [desk.("held(item) = [item].first", "def poke = (me = self; Far.new.run { me.take(self) })\n  def take(one) = held(one)", call: "held(self)", after: "class Far\n  def run(&) = instance_exec(&)\nend\n"), "Desk.new.poke", "Desk#held(item)"],
  "a self beside a doubt" => ["class Desk\n  def go = (one = 1; one = \"a\" if @on; Kept.new.held(self, one))\n  def poke = (one = 1; one = \"a\" if @on; Far.new.run { Kept.new.held(self, one) })\nend\nclass Far\n  def run(&) = instance_exec(&)\nend\nclass Kept\n  def keep(one) = held(one, 1)\n  def held(item, two) = take(item)\n  private def take(item) = [item].first\nend\n", "Desk.new.poke", "Kept#take(item)"],
  # G2: module_function.
  "a module_function that hands self on" => ["module Way\n  module_function\n\n  def go = Kept.new.go(self)\nend\nclass Low\n  include Way\n  def far = go\nend\nclass Kept\n  def go(one) = held(one)\n  private def held(item) = [item].first\nend\n", "Low.new.far", "Kept#held(item)"],
  "a module_function by a name of a list" => ["module Way\n  def go = keep(self)\n  def keep(one) = [one].first\n  %i[go keep].each { module_function _1 }\nend\nclass Low\n  include Way\nend\n", "Way.go", "Way#keep(one)"],
  "a module_function in a string" => ["module Way\n  def go = keep(self)\n  private def keep(one) = [one].first\nend\nWay.class_eval(\"module_function :go, :keep\")\nclass Low\n  include Way\n  def far = go\nend\n", "Way.go", "Way#keep(one)"],
  "a module_function in another file's body" => [{ "probe.rb" => "require_relative \"b\"\nmodule Way\n  module_function\nend\nclass Low\n  include Way\n  def far = go\nend\n", "b.rb" => "module Way\n  def go = keep(self)\n  private def keep(one) = [one].first\nend\n" }, "Low.new.far", "Way#keep(one)"],
  "a module_function after an alias" => ["module Way\n  def go = keep(self)\n  def keep(one) = [one].first\n  alias far go\n  module_function :far, :keep\nend\nclass Low\n  include Way\n  def near = go\nend\n", "Way.far", "Way#keep(one)"],
  # G8: a def at the top of a file.
  "right, a def at the top" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\n", "Desk.new.go", "Object#topkeep(item)"],
  "a def at the top, by a method object of another" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\n  def poke(way) = \"x\".then(&1.method(way))\nend\n", "Desk.new.poke(:topkeep)", "Object#topkeep(item)"],
  "a def at the top, through super of a class" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\nclass Low\n  def topkeep(item) = super(\"x\")\nend\n", "Low.new.topkeep(1)", "Object#topkeep(item)"],
  "a def at the top, through a bare super" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\nclass Low\n  def topkeep(item) = super\nend\n", "Low.new.topkeep(\"x\")", "Object#topkeep(item)"],
  "a def at the top, called in a singleton" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\n  class << self\n    def far = topkeep(\"x\")\n  end\nend\n", "Desk.far", "Object#topkeep(item)"],
  "a def at the top, called at the top" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\nFAR = topkeep(\"x\")\n", "FAR", "Object#topkeep(item)"],
  "a def at the top, called in a class body" => ["def topkeep(item) = [item].first\nclass Desk\n  FAR = topkeep(\"x\")\n  def go = topkeep(1)\nend\n", "Desk::FAR", "Object#topkeep(item)"],
  "a def at the top, called in a block of define_method" => ["def topkeep(item) = [item].first\nclass Desk\n  define_method(:far) { topkeep(\"x\") }\n  def go = topkeep(1)\nend\n", "Desk.new.far", "Object#topkeep(item)"],
  "a def at the top, called in a Struct's block" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\nSeat = Struct.new(:one) { def far = topkeep(one) }\n", "Seat.new(\"x\").far", "Object#topkeep(item)"],
  "a def at the top, called in a module's own def" => ["def topkeep(item) = [item].first\nclass Desk\n  def go = topkeep(1)\nend\nmodule Way\n  def self.far = topkeep(\"x\")\nend\n", "Way.far", "Object#topkeep(item)"],
  "a def at the top, called in BEGIN and at_exit" => ["def topkeep(item) = $kept = item\nclass Desk\n  def go = topkeep(1)\nend\nTracePoint.new(:c_call) { topkeep(\"x\") }.enable { 1.to_s }\n", "$kept", "Object#topkeep(item)"],
  "a def at the top in another file too" => [{ "probe.rb" => "require_relative \"b\"\nclass Desk\n  def go = topkeep(1)\nend\n", "b.rb" => "def topkeep(item) = [item].first\nclass Low\n  def go = topkeep(\"x\")\nend\n" }, "Low.new.go", "Object#topkeep(item)"],
  "a def at the top in a condition" => ["if true\n  def topkeep(item) = [item].first\nend\nclass Desk\n  def go = topkeep(1)\n  def far = topkeep(\"x\")\nend\n", "Desk.new.far", "Object#topkeep(item)"],
  "a def at the top, reopened by Kernel" => ["def topkeep(item) = [item].first\nmodule Kernel\n  def far = topkeep(\"x\")\nend\nclass Desk\n  def go = topkeep(1)\nend\n", "1.far", "Object#topkeep(item)"],
  "a def at the top, called by an operator write" => ["def topkeep=(item)\n  $kept = item\nend\nclass Desk\n  def go = self.topkeep = 1\n  def far = (self.topkeep, one = \"x\", 1)\nend\n", "(Desk.new.far; $kept)", "Object#topkeep=(item)"],
  "a def at the top that Ruby calls" => ["def to_ary(item = \"x\") = [item]\nclass Desk\n  def go = to_ary(1)\nend\n", "(one, = Desk.new; one)", "Object#to_ary(item)"],
  # G9: any value, given back.
  "right, given back" => [desk.("held(item) = item", "def poke(any) = held(any)"), "Desk.new.poke(\"x\")", "Desk#held"],
  "given back or a default" => [desk.("held(item = 2) = item", "def poke(any) = held(any)"), "Desk.new.send(:held)", "Desk#held"],
  "given back, replaced in a block" => [desk.("held(item)\n    [1].each { item = 2 }\n    item\n  end", "def poke(any) = held(any)"), "Desk.new.poke(\"x\") == 2 ? :odd : 1", "Desk#held"],
  "given back or nil" => [desk.("held(item) = (item if @on)", "def poke(any) = held(any)"), "Desk.new.poke(\"x\")", "Desk#held"],
  "given back by a class below in another way" => [desk.("held(item) = item", "def poke(any) = held(any)", after: "class Low < Desk\n  private def held(item) = \"x\"\nend\n"), "Low.new.go", "Desk#held"],
  # G6: a new on a constant that no signature types.
  "a constant of a pick" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\nend\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Tool.new(1)\nend\nTool = Maker.instance_method(:make).owner && ObjectSpace.each_object(Class).find { _1.name == \"Bo\" + \"x\" }\n", "Maker.new.other.held", "Box#held"],
  "a constant of const_source" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\nend\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Tool.new(1)\nend\nTool = Object.const_get(\"Bo\" + \"x\")\n", "Maker.new.other.held", "Box#held"],
  "a constant an autoload gives" => [{ "probe.rb" => "class Box\n  attr_reader :held\n  def initialize(held) = @held = held\nend\nautoload :Tool, File.join(__dir__, \"b.rb\")\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Tool.new(1)\nend\n", "b.rb" => "eval(\"To\" + \"ol = Bo\" + \"x\")\n" }, "Maker.new.other.held", "Box#held"],
  "a constant a gem gives the app's class" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\nend\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Tool.new(1)\nend\nMaker.const_missing(:A) rescue nil\nmodule Way\n  def const_missing(name) = Box\nend\nMaker.extend(Way)\n", "Maker.new.other.held", "Box#held"],
  "a constant with ||=" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\nend\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Tool.new(1)\nend\nTool ||= [Box].first\n", "Maker.new.other.held", "Box#held"],
  "a constant of self" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\n  Tool = [self].first\nend\nclass Maker\n  def make = Box.new(\"a\")\n  def other = Box::Tool.new(1)\nend\n", "Maker.new.other.held", "Box#held"],
  "a constant of inherited" => ["class Box\n  attr_reader :held\n  def initialize(held) = @held = held\n  def self.inherited(low) = Object.const_set(low.name + \"s\", low)\nend\nclass Low < Box\nend\nclass Maker\n  def make = Low.new(\"a\")\n  def other = Lows.new(1)\nend\n", "Maker.new.other.held", "Box#held"]
}.freeze
part = ENV.fetch("PART", nil)
CASES = FORMS.each_with_index.select { |_, at| part.nil? || at % 3 == part.to_i }.map { |(name, (source, value, target)), _| [name, source, value, target.sub(/\(.*/, "")] }.freeze
