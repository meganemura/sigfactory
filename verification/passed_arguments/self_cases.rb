# frozen_string_literal: true
# `Note.new(self)` where self is not a plain Order: each beside a call that gives the class.
NOTE = "class Note\n  attr_reader :of\n  def initialize(of) = @of = of\nend\n"
C2 = {}
f = ->(body, more = "") { NOTE + "class Order\n  def plain = Note.new(self)\n#{body.gsub(/^(?=.)/, "  ")}\nend\n#{more}" }
dsl = "class Dsl\n  def %s(*, &block) = instance_exec(&block)\nend\n"
mm = "class Dsl\n  def method_missing(name, *, &block) = instance_exec(&block)\n  def respond_to_missing?(*) = true\nend\n"
C2["control"] = [f.("def go = Note.new(self)"), "Order.new.go.of", "Note#of"]
C2["control each"] = [f.("def go = [1].map { Note.new(self) }.first"), "Order.new.go.of", "Note#of"]
%w[each map find_each in_batches tap then fetch each_with_index synchronize transaction loop].each do |n|
  C2["own #{n}"] = [f.("def go(d = Dsl.new) = d.#{n} { Note.new(self) }", format(dsl, n)), "Order.new.go.of", "Note#of"]
  C2["missing #{n}"] = [f.("def go(d = Dsl.new) = d.#{n} { Note.new(self) }", mm), "Order.new.go.of", "Note#of"]
end
C2["singleton def"] = [f.("def go(o = +\"s\")\n  def o.go = Note.new(self)\n  o.go\nend"), "Order.new.go.of", "Note#of"]
C2["default of a singleton def"] = [f.("def go(o = +\"s\")\n  def o.go(n = Note.new(self)) = n\n  o.go\nend"), "Order.new.go.of", "Note#of"]
C2["default of a singleton def, a line with both"] = [f.("def go(o = +\"s\") = (def o.go(n = Note.new(self)) = n; Note.new(self); o.go)"), "Order.new.go.of", "Note#of"]
C2["singleton class block"] = [f.("def go(o = +\"s\")\n  class << o\n    def go = Note.new(self)\n  end\n  o.go\nend"), "Order.new.go.of", "Note#of"]
C2["instance_exec inside each"] = [f.("def go = [1].map { \"s\".instance_exec { Note.new(self) } }.first"), "Order.new.go.of", "Note#of"]
C2["each inside instance_exec"] = [f.("def go = \"s\".instance_exec { [1].map { Note.new(self) } }.first"), "Order.new.go.of", "Note#of"]
C2["each in a lambda run elsewhere"] = [f.("def go = \"s\".instance_exec(&-> (_ = 1) { [1].map { Note.new(self) } }).first"), "Order.new.go.of", "Note#of"]
C2["class method"] = [f.("def self.go = Note.new(self)"), "Order.go.of", "Note#of"]
C2["class method of a subclass"] = [f.("def self.go = Note.new(self)", "class Sub < Order\nend\n"), "Sub.go.of", "Note#of"]
C2["class << self"] = [f.("class << self\n  def go = Note.new(self)\nend"), "Order.go.of", "Note#of"]
C2["module"] = [f.("include Turn\ndef a = 1").sub("class Order", "module Turn\n  def go = Note.new(self)\nend\nclass Order"), "\"s\".extend(Turn).go.of", "Note#of"]
C2["module_function"] = [f.("", "module Turn\n  module_function\n\n  def go = Note.new(self)\nend\n"), "Turn.go.of", "Note#of"]
C2["Struct block"] = [f.("", "Line = Struct.new(:a) do\n  def go = Note.new(self)\nend\n"), "Line.new(1).go.of", "Note#of"]
C2["Data block below"] = [f.("", "Line = Data.define(:a) do\n  def go = Note.new(self)\nend\n"), "Line.new(a: 1).go.of", "Note#of"]
C2["Class.new block"] = [f.("", "Line = Class.new(Order) do\n  def go = Note.new(self)\nend\n"), "Line.new.go.of", "Note#of"]
C2["Class.new block in the class"] = [f.("Line = Class.new do\n  def go = Note.new(self)\nend"), "Order::Line.new.go.of", "Note#of"]
C2["refinement"] = [f.("", "module Fine\n  refine String do\n    def go = Note.new(self)\n  end\nend\nmodule Use\n  using Fine\n  def self.go = \"s\".go\nend\n"), "Use.go.of", "Note#of"]
C2["a constant reopened under another name"] = [f.("", "class Other\nend\nmodule Deep\n  Order = ::Other\n  class Order\n    def go = Note.new(self)\n  end\nend\n"), "Other.new.go.of", "Note#of"]
C2["self in class_eval string"] = [f.("class_eval \"def go = Note.new(self)\"\ndef z = 1"), "Order.new.go.of", "Note#of"]
C2["at the top"] = [NOTE + "class Order\n  def plain = Note.new(self)\nend\ndef go = Note.new(self)\n", "send(:go).of", "Note#of"]
C2["frozen or other"] = [f.("def go(x = \"s\") = Note.new(x || self)"), "Order.new.go.of", "Note#of"]
C2["self or nil"] = [f.("def go(x = true) = Note.new(x ? nil : self)"), "Order.new.go.of", "Note#of"]
C2["a list of self"] = [f.("def go = Note.new([self])"), "Order.new.go.of", "Note#of"]
C2["self's dup"] = [f.("def go = Note.new(dup)\ndef dup = \"s\""), "Order.new.go.of", "Note#of"]
C2["self's then"] = [f.("def go = Note.new(self.then { 1 })"), "Order.new.go.of", "Note#of"]
C2["self's itself"] = [f.("def go = Note.new(itself)\ndef itself = 1"), "Order.new.go.of", "Note#of"]
C2["self's tap"] = [f.("def go = Note.new(tap { 1 })\ndef tap = 1"), "Order.new.go.of", "Note#of"]
C2["new of a class that is built elsewhere"] = [f.("def go = Note.new(self)\ndef self.new(*) = \"s\""), "Order.allocate.go.of", "Note#of"]
C2["Order as a module's class"] = [f.("def self.included(b) = b.new", "Low = Order.instance_method(:plain)\n"), "Low.bind_call(Order.new).of", "Note#of"]
C2["Kernel def in a class body"] = [f.("Object.class_eval do\n  def go = Note.new(self)\nend"), "\"s\".go.of", "Note#of"]
C2["def inside a class_eval in def"] = [f.("def self.set(k = String) = k.class_eval { def go = Note.new(self) }"), "(Order.set; \"s\".go.of)", "Note#of"]
C2["def inside a def"] = [f.("def go\n  Order.define_singleton_method(:x) { 1 }\n  def later = Note.new(self)\n  later\nend"), "Order.new.go.of", "Note#of"]
C2["BasicObject"] = [f.("", "class Bare < BasicObject\n  def go = ::Note.new(self)\nend\n"), "Bare.new.go.of.__id__", "Note#of"]
C2["module extended by a class"] = [f.("extend Turn").sub("class Order", "module Turn\n  def go = Note.new(self)\nend\nclass Order"), "Order.go.of", "Note#of"]
C2["a def handed to define_method"] = [f.("", "class Other\n  define_method(:go, &->(*) { Note.new(self) })\nend\n"), "Other.new.go.of", "Note#of"]
C2["each with a splat of self"] = [f.("def go = Note.new(*self)\ndef to_a = [1]"), "Order.new.go.of", "Note#of"]
C2["the caller's own coerced"] = [f.("def go = Note.new(+self)\ndef +@ = 1"), "Order.new.go.of", "Note#of"]
CASES = C2.map { |n, (s, x, t)| [n, s, x, t] }.freeze
