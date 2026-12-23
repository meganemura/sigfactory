# frozen_string_literal: true

# A call whose value nobody reads runs another body, which changes something
# that a later line reads. Each form stands beside a control in which no other
# body answers.

d = ->(name, body, on, off, before: "", expr: "Box.new.go", m: "Box#go") { t = ->(o) { "#{before}class Box\n#{body.gsub(/^/, "  ")}\nend\n#{o}" }; [["#{name}, control", t.(off), expr, m], [name, t.(on), expr, m]] }
P = ->(b) { "module Kernel\n  def format(*xs) = #{b}\nend\n" }
Q = P.("1").sub("format", "formal")
CASES = [
  d.("list through a private def", "def go\n  xs = [1]\n  put(xs)\n  xs\nend\nprivate def put(out)\n  format(out)\n  1\nend", P.("xs[0].push(:s)"), Q),
  d.("list through size", "def go\n  xs = [1]\n  put(xs.size)\n  xs\nend\nprivate def put(out)\n  format(out)\n  1\nend", P.("1"), Q),
  d.("list in a variable", "def initialize = @xs = [1]\ndef go\n  format(\"a\")\n  @xs\nend\ndef more = @xs << :s", P.("more"), Q),
  d.("list in a variable, only read", "def initialize = @xs = [1]\ndef xs = @xs\ndef go\n  format(\"a\")\n  @xs\nend", P.("xs.push(:s)").sub("(*xs)", "(*)"), Q),
  d.("guard, a nil writer", "def initialize = @x = 1\ndef clear = @x = nil\ndef go\n  return 2 if @x.nil?\n  format(self)\n  @x\nend", P.("xs[0].clear"), Q),
  d.("guard, a nil writer on self", "def initialize = @x = 1\ndef clear = @x = nil\ndef go\n  return 2 if @x.nil?\n  format(\"a\")\n  @x\nend", P.("clear"), Q),
  d.("guard, a reader", "attr_reader :x\ndef initialize = @x = 1\ndef clear = @x = nil\ndef go\n  return 2 if x.nil?\n  format(\"a\")\n  x\nend", P.("clear"), Q),
  d.("guard, positive if", "attr_reader :x\ndef initialize = @x = 1\ndef clear = @x = nil\ndef go\n  if x\n    format(\"a\")\n    x\n  else\n    2\n  end\nend", P.("clear"), Q),
  d.("guard on a local's reader", "attr_reader :x\ndef initialize = @x = 1\ndef clear = @x = nil\ndef go\n  one = Box.new\n  if one.x\n    format(one)\n    one.x\n  else\n    2\n  end\nend", P.("xs[0].clear"), Q),
  d.("guard, an own note", "attr_reader :x\ndef initialize = @x = 1\ndef clear = @x = nil\ndef note(a) = 1\ndef go\n  if x\n    note(\"a\")\n    x\n  else\n    2\n  end\nend", "class Low < Box\n  def note(a) = clear\nend\n", "class Low < Box\nend\n", expr: "Low.new.go"),
  d.("ivar guard, an own note", "def initialize = @x = 1\ndef clear = @x = nil\ndef note(a) = 1\ndef go\n  return 2 unless @x\n  note(\"a\")\n  @x\nend", "class Low < Box\n  def note(a) = clear\nend\n", "class Low < Box\nend\n", expr: "Low.new.go"),
  d.("settled by a private fill", "def go\n  fill(\"a\")\n  @x\nend\nprivate def fill(a) = @x = 1", "class Low < Box\n  private def fill(a) = nil\nend\n", "class Low < Box\nend\n", expr: "Low.new.go"),
  d.("settled in initialize by a private fill", "def initialize\n  fill(\"a\")\n  format\nend\ndef go = @x\nprivate def fill(a) = @x = 1", "class Low < Box\n  private def fill(a) = nil\nend\n", "class Low < Box\nend\n", expr: "Low.new.go"),
  d.("parameter of the body below", "def put\n  note(:s)\n  1\nend\nprivate def note(x) = 1", "class Low < Box\n  def kept = @x\n  def one = note(1)\n  private def note(x) = @x = x\nend\n", "class Low < Box\n  def kept = @x\n  def one = note(1)\n  private def note(x) = @x = x\nend\n".sub("class Low < Box", "class Low"), expr: "Low.new.tap(&:put).kept", m: "Low#kept"),
  d.("parameter of the body below by keyword", "def put\n  note(a: :s)\n  1\nend\nprivate def note(a:) = 1", "class Low < Box\n  def kept = @x\n  def one = note(a: 1)\n  private def note(a:) = @x = a\nend\n", "class Low\n  def kept = @x\n  def one = note(a: 1)\n  private def note(a:) = @x = a\nend\n", expr: "Low.new.tap(&:put).kept", m: "Low#kept"),
  d.("parameter of a body in Kernel", "def put\n  format(:s)\n  1\nend\ndef kept = @x\ndef one = keep(1)\nprivate def keep(x) = @x = x", P.("keep(xs[0])"), Q, expr: "Box.new.tap(&:put).kept", m: "Box#kept"),
  d.("a local that a kept proc writes", "def run = @run.call\ndef go\n  x = nil\n  @run = -> { x = nil }\n  x = 1\n  format(\"a\")\n  x\nend", P.("run"), Q),
  d.("a local tested, that a kept proc writes", "def run = @run.call\ndef go\n  x = 1\n  @run = -> { x = nil }\n  if x\n    format(\"a\")\n    x\n  else\n    2\n  end\nend", P.("run"), Q),
  d.("a constant's reader tested", "class << self\n  attr_accessor :on\nend\nself.on = 1\ndef go\n  if Box.on\n    format(\"a\")\n    Box.on\n  else\n    2\n  end\nend", P.("Box.on = nil"), Q),
].flatten(1).freeze
