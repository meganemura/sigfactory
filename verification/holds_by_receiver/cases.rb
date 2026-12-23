# frozen_string_literal: true

# Ways past the rules that let a type stand beside a method another body may
# answer: an object of a struct with no name (S), a module put ahead of a
# class's own methods (P), and a call whose value nobody reads (D).
# Each expression gives a value the plain reading of the code does not show.

STRUCT = "Struct.new(:to_s).new(1)"
NAMED = "Struct.new(:id) { def self.name = :s }"
KERNEL = ->(body) { "module Kernel\n  def format(*xs, **ys) = #{body}\nend\n" }
row = ->(name, text, expr, method) { [name, text, expr, method] }
drop = ->(name, body, other, before: "", expr: "Box.new.go") { ["D: #{name}", "#{before}class Box\n#{body.gsub(/^/, "  ")}\nend\n#{other}", expr, "Box#go"] }
CASES = [
  row.("S control: to_s of a class", "class Box\n  def label = to_s\nend\nROWS = [#{STRUCT}]\n", "Box.new.label", "Box#label"),
  row.("S control: name of a class", "class Box\n  def label = self.class.name\nend\nROWS = [#{NAMED}.new(1)]\n", "Box.new.label", "Box#label"),
  row.("S: a delegator that holds one", "require \"delegate\"\nclass Show < SimpleDelegator\n  def label = to_s\nend\n", "Show.new(#{STRUCT}).label", "Show#label"),
  row.("S: a delegator that holds one, to_s in the text", "require \"delegate\"\nclass Show < SimpleDelegator\n  def label = to_s\nend\nROWS = [#{STRUCT}]\n", "Show.new(ROWS[0]).label", "Show#label"),
  row.("S: self.class in a method of Object", "class Object\n  def label = self.class.name\nend\nROWS = [#{NAMED}.new(1)]\n", "ROWS[0].label", "Object#label"),
  row.("S: self.class in a method of Kernel", "module Kernel\n  def label = self.class.name\nend\nROWS = [#{NAMED}.new(1)]\n", "ROWS[0].label", "Kernel#label"),
  row.("S: self.class in a method of Struct", "class Struct\n  def label = self.class.name\nend\nROWS = [#{NAMED}.new(1)]\n", "ROWS[0].label", "Struct#label"),
  row.("S: a method of Class", "class Class\n  def label = name\nend\nROWS = [#{NAMED}]\n", "ROWS[0].label", "Class#label"),
  row.("S: a method of Module", "class Module\n  def label = to_s\nend\nROWS = [Struct.new(:id) { def self.to_s = :s }]\n", "ROWS[0].label", "Module#label"),
  row.("S: a class method of Object", "class Object\n  def self.label = name\nend\nROWS = [#{NAMED}]\n", "ROWS[0].label", "Object.label"),
  row.("S: a class method of Struct", "class Struct\n  def self.label = to_s\nend\nROWS = [Struct.new(:id) { def self.to_s = :s }]\n", "ROWS[0].label", "Struct.label"),
  row.("S: the class of a value that a call is handed", "class Box\n  def go(one) = one.class.name\n  def run = go(#{NAMED}.new(1))\nend\n", "Box.new.run", "Box#go"),
  row.("S: a class that a call is handed", "class Box\n  def go(one) = one.name\n  def run = go(#{NAMED})\nend\n", "Box.new.run", "Box#go"),
  row.("S: a block that the project's own method moves", "class Box\n  def on(one, &) = one.instance_exec(&)\n  def go = on(#{STRUCT}) { to_s }\nend\n", "Box.new.go", "Box#go"),
  row.("S: a block that a def keeps and another runs", "class Box\n  def go\n    x = \"\"\n    run = proc { x = to_s }\n    ROWS[0].instance_exec(&run)\n    x\n  end\nend\nROWS = [#{STRUCT}]\n", "Box.new.go", "Box#go"),
  row.("S: a class made below one that a local holds", "row = Struct.new(:to_s)\nRow = Class.new(row) do\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: a class below one whose members a call is given", "def pick(*names) = Struct.new(*names)\nclass Row < pick(:to_s)\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: a class below one in a list", "ROWS = [Struct.new(:to_s)]\nclass Row < ROWS[0]\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: a class below a class in place below one", "class Row < Class.new(Struct.new(:to_s))\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: a class below one that a method of a module gives", "module Kit\n  def self.row = Struct.new(:to_s)\nend\nclass Row < Kit.row\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: a class below one that a constant of a module holds", "module Kit\n  Row = [Struct.new(:to_s)].first\nend\nclass Row < Kit::Row\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("S: comparable", "class Object\n  def label = to_s\nend\nclass Box\n  def go = [ROWS[0]].map(&:label)[0]\nend\nROWS = [#{STRUCT}]\n", "Box.new.go", "Box#go"),
  row.("P control: a module without the name", "module Mark\n  def make = :s\nend\nclass Box\n  def self.go = name.to_s\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("P: two modules", "module One\nend\nmodule Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(One, Mark)\n", "Box.go", "Box.go"),
  row.("P: another module of the name", "module Mark\nend\nmodule Kit\n  module Mark\n    def to_s = :s\n  end\n  Box.singleton_class.prepend(Mark)\nend\n".sub("module Kit", "class Box\n  def self.go = to_s\nend\nmodule Kit"), "Box.go", "Box.go"),
  row.("P: a constant that holds the module", "module Real\n  def to_s = :s\nend\nMark = Real\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("P: one of two modules", "module Mark\nend\nmodule Real\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend([Mark, Real].last)\n", "Box.go", "Box.go"),
  row.("P: a module made in place", "class Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(Module.new { def to_s = :s })\n", "Box.go", "Box.go"),
  row.("P: send", "module Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.send(:prepend, Mark)\n", "Box.go", "Box.go"),
  row.("P: a module that gets another later", "module Deep\n  def to_s = :s\nend\nmodule Mark\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(Mark)\nMark.include(Deep)\n", "Box.go", "Box.go"),
  row.("P: a module with a reader", "module Mark\n  attr_reader :to_s\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("P: a module with an alias", "module Mark\n  def one = :s\n  alias to_s one\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("P: a block on the singleton class", "module Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nBox.singleton_class.class_eval { prepend Mark }\n", "Box.go", "Box.go"),
  row.("P: the singleton class in a local", "module Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nup = Box.singleton_class\nup.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("P: a class below", "module Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nclass Low < Box\nend\nLow.singleton_class.prepend(Mark)\n", "Low.go", "Box.go"),
  row.("P: the singleton class of Object", "module Mark\n  def to_s = :s\nend\nclass Box\n  def self.go = to_s\nend\nObject.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  drop.("control", "def go\n  format(\"a\")\n  1\nend", KERNEL.(":s")),
  drop.("a variable in two bodies of initialize's call", "def initialize\n  fill(\"a\")\n  1\nend\ndef fill(x) = @x = 1\ndef go = @x", "class Low < Box\n  def fill(x) = nil\nend\n", expr: "Low.new.go"),
  drop.("a variable that a call fills first", "def go\n  fill(\"a\")\n  @x\nend\ndef fill(x) = @x = 1", "class Low < Box\n  def fill(x) = nil\nend\n", expr: "Low.new.go"),
  drop.("an own method that never returns", "def halt(x) = raise(x)\ndef go(x = nil)\n  halt(\"a\") if x.nil?\n  x\nend", "class Low < Box\n  def halt(x) = nil\nend\n", expr: "Low.new.go"),
  drop.("an own method that never returns, else", "def halt(x) = raise(x)\ndef go(big = true)\n  if big\n    x = nil\n    halt(\"a\")\n  else\n    x = 1\n  end\n  x\nend", "class Low < Box\n  def halt(x) = nil\nend\n", expr: "Low.new.go"),
  drop.("an own class method that never returns", "def self.halt(x) = raise(x)\ndef go(big = true)\n  if big\n    x = nil\n    Box.halt(\"a\")\n  else\n    x = 1\n  end\n  x\nend", "module Late\n  def halt(x) = nil\nend\nBox.singleton_class.prepend(Late)\n"),
  drop.("a list that another def is handed", "def go\n  xs = [1]\n  put(xs)\n  xs\nend\ndef put(out)\n  format(out)\n  1\nend", KERNEL.("xs[0].push(:s)")),
  drop.("a list that another private def is handed", "def go\n  xs = [1]\n  put(xs)\n  xs\nend\nprivate def put(out)\n  format(out)\n  1\nend", KERNEL.("xs[0].push(:s)")),
  drop.("a list in a variable that another def is handed", "def initialize = @xs = [1]\ndef go\n  put(@xs)\n  @xs\nend\ndef put(out)\n  format(out)\n  1\nend", KERNEL.("xs[0].push(:s)")),
  drop.("a list in a constant", "XS = [1]\ndef go\n  format(\"a\")\n  XS\nend", KERNEL.("Box::XS.push(:s)")),
  drop.("a list that a reader gives", "def initialize = @xs = [1]\ndef xs = @xs\ndef go\n  format(self)\n  @xs\nend", KERNEL.("xs[0].xs.push(:s)")),
  drop.("a list of a class below Array", "def go\n  xs = Till.new([1])\n  format(xs)\n  xs.first\nend", KERNEL.("xs[0].unshift(:s)"), before: "class Till < Array\nend\n"),
  drop.("a list that map! runs over", "def go\n  xs = [1]\n  xs.map!.each { \"a\".upcase }\n  xs\nend", "class String\n  def upcase = :s\nend\n"),
  drop.("a list that map! runs over by index", "def go\n  xs = [1]\n  xs.map!.each_with_index { \"a\".upcase }\n  xs\nend", "class String\n  def upcase = :s\nend\n"),
  drop.("an own each that keeps what its block gives", "def each = @kept = yield\ndef go\n  each { \"a\".upcase }\n  @kept\nend", "class String\n  def upcase = :s\nend\n"),
  drop.("an own test that keeps its block", "def self.test(&run) = define_method(:run, &run)\ntest { \"a\".upcase }\ndef go = run", "class String\n  def upcase = :s\nend\n"),
  drop.("a proc in a variable", "def go\n  x = 1\n  @run = -> { x = :s }\n  format(self)\n  x\nend\ndef run = @run", KERNEL.("xs[0].run.call")),
  drop.("a proc in a constant", "RUNS = []\ndef go\n  x = 1\n  RUNS << -> { x = :s }\n  format(\"a\")\n  x\nend", KERNEL.("Box::RUNS[0].call")),
  drop.("a variable that a guard tests", "def initialize = @x = 1\nattr_writer :x\ndef go\n  return 2 if @x.nil?\n  format(self)\n  @x\nend", KERNEL.("xs[0].x = nil")),
  drop.("a variable that two calls test", "def initialize = @x = 1\nattr_accessor :x\ndef go\n  return 2 if x.nil?\n  format(self)\n  x\nend", KERNEL.("xs[0].x = nil")),
  drop.("a block's argument of another type", "def go\n  y = 1\n  [2].each(&method(:keep))\n  @y\nend\ndef keep(x) = @y = x", "class Array\n  def each = yield(:s)\nend\n"),
  drop.("the parameter of the body that answers", "def format(x) = @x = x\ndef go = @x\ndef put\n  puts(:s)\n  1\nend\nalias puts format", "", expr: "Box.new.tap(&:put).go"),
  drop.("the parameter of a body in a module", "include Kit\ndef go\n  format(:s)\n  @x\nend", "", before: "module Kit\n  def format(x) = @x = x\nend\n"),
  drop.("the parameter of a class method that answers", "def go\n  Box.format(1)\n  Box.kept\nend\ndef self.format(x) = @x = x\ndef self.kept = @x", "class Low < Box\n  def self.format(x) = @x = :s\nend\n"),
  drop.("a call that catch ends", "def go\n  x = 1\n  catch(:a) do\n    x = nil\n    throw(:a)\n    x = 2\n  end\n  x\nend", "class Box\n  def throw(*) = 1\nend\n"),
  drop.("a method that a library never returns from", "def go(big = true)\n  if big\n    x = nil\n    Process.exit!(1)\n  else\n    x = 1\n  end\n  x\nend", "module Late\n  def exit!(*) = nil\nend\nProcess.singleton_class.prepend(Late)\n"),
  drop.("a thread's exit", "def go(big = true)\n  if big\n    x = nil\n    Thread.exit\n  else\n    x = 1\n  end\n  x\nend", "module Late\n  def exit(*) = nil\nend\nThread.singleton_class.prepend(Late)\n")
].freeze
