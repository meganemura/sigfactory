# frozen_string_literal: true

# A call that another body answers than the checker reads, in a statement
# that gives its value to no one. The lines after it keep their types, unless
# the other body, or the call itself, may change what they stand on.
KIT = "module Kit\n  def note(*) = 1\nend\nclass Object\n  include Kit\nend\n"
row = lambda do |name, body, other, expr = "Box.new.go", before: ""|
  [name, "#{before}class Box\n#{body.gsub(/^/, "  ")}\nend\n#{other}\n", expr, "Box#go"]
end
CASES = [
  row.("control: a dropped format", "def go\n  format(\"%d\", 1)\n  2\nend", "module Kernel\n  def format(*) = :s\nend"),
  row.("control: a dropped puts", "def go\n  puts \"a\"\n  \"b\"\nend", "class Box\n  def puts(*) = :s\nend"),
  row.("control: in the arguments of a dropped call", "def go\n  puts \"a\".upcase\n  2\nend", "class String\n  def upcase = \"s\"\nend"),
  row.("control: under a condition", "def go(big = true)\n  puts(\"a\".upcase) if big\n  2\nend", "class String\n  def upcase = \"s\"\nend"),
  row.("control: in a block of each", "def go\n  2.times { puts \"a\".upcase }\n  2\nend", "class String\n  def upcase = \"s\"\nend"),
  row.("the value goes to a local", "def go\n  x = \"a\".upcase\n  x\nend", "class String\n  def upcase = :s\nend"),
  row.("the value is the last one", "def go\n  \"a\".upcase\nend", "class String\n  def upcase = :s\nend"),
  row.("the value is the last of an if", "def go(big = true)\n  if big\n    \"a\".upcase\n  end\nend", "class String\n  def upcase = :s\nend"),
  row.("the value is the last of a map", "def go\n  [1].map { \"a\".upcase }\nend", "class String\n  def upcase = :s\nend"),
  row.("the value is the last of a begin", "def go\n  begin\n    \"a\".upcase\n  ensure\n    1\n  end\nend", "class String\n  def upcase = :s\nend"),
  row.("the value is the last of a then", "def go = 1.then { \"a\".upcase }", "class String\n  def upcase = :s\nend"),
  row.("the value goes to a break", "def go\n  2.times { break \"a\".upcase }\nend", "class String\n  def upcase = :s\nend"),
  row.("a list that push fills", "def go\n  xs = [1]\n  xs.push(2)\n  xs\nend", "class Array\n  def push(*) = concat([:s])\nend"),
  # The probe reads the value in the same process, and RBS counts lists of its
  # own there, so the method fills this one alone.
  row.("a list that count fills", "def go\n  xs = [1]\n  xs.count\n  xs\nend", "class Array\n  def count(*) = ((self << :s if first == 1); size)\nend"),
  row.("a list that is handed on", "def go\n  xs = [1]\n  puts xs\n  xs\nend", "module Kernel\n  def puts(xs) = xs << :s\nend"),
  row.("a list handed on by a keyword", "def go\n  xs = [1]\n  format(\"\", a: xs)\n  xs\nend", "module Kernel\n  def format(_, a:) = a << :s\nend"),
  row.("a list handed on in a list", "def go\n  xs = [1]\n  puts [xs]\n  xs\nend", "module Kernel\n  def puts(xs) = xs[0] << :s\nend"),
  row.("a list handed on by a splat", "def go\n  xs = [[1]]\n  puts(*xs)\n  xs\nend", "module Kernel\n  def puts(xs) = xs << :s\nend"),
  row.("a hash that is handed on", "def go\n  xs = { a: 1 }\n  puts xs\n  xs\nend", "module Kernel\n  def puts(xs) = xs[:a] = :s\nend"),
  row.("a set that is handed on", "def go\n  xs = Set[1]\n  puts xs\n  xs.to_a\nend", "module Kernel\n  def puts(xs) = xs << :s\nend", before: "require \"set\"\n"),
  row.("a list in a variable", "def initialize = @xs = [1]\ndef go\n  puts @xs\n  @xs\nend", "module Kernel\n  def puts(xs) = xs << :s\nend"),
  row.("a list that its class holds", "def go\n  push(1)\n  first\nend", "class Array\n  def push(*) = concat([:s])\nend", "Till.new.go", before: "class Till < Array\n  def go\n    push(1)\n    first\n  end\nend\n"),
  row.("a list in the receiver of a chain", "def go\n  xs = [1]\n  \"a\".itself.instance_exec(xs, &:hash)\n  xs\nend", "class String\n  def itself = Till.new\nend\nclass Till\n  def instance_exec(xs) = xs << :s\nend"),
  row.("a list handed to what the other body gives", "def go\n  xs = [1]\n  \"a\".dup.concat(xs.first.to_s)\n  xs\nend", "class String\n  def dup = Till.new\nend\nclass Till\n  def concat(*) = 1\nend"),
  row.("a proc that writes a local", "def go\n  x = 1\n  add = -> { x = :s }\n  format(add)\n  x\nend", "module Kernel\n  def format(add) = add.call\nend"),
  row.("a method object of a list", "def go\n  xs = [1]\n  format(xs.method(:push))\n  xs\nend", "module Kernel\n  def format(add) = add.call(:s)\nend"),
  row.("the binding of the def", "def go\n  x = 1\n  puts binding\n  x\nend", "module Kernel\n  def puts(all) = all.local_variable_set(:x, :s)\nend"),
  row.("a block that gets another value", "def go\n  y = 1\n  3.then { |x| y = x }\n  y\nend", "class Integer\n  def then = yield(:s)\nend"),
  row.("a block that a dropped call runs", "def go\n  y = 1\n  2.times { |x| y = x }\n  y\nend", "class Integer\n  def times = yield(:s)\nend"),
  row.("a raise that does not", "def go\n  raise \"a\" if true\n  1\nend", "class Box\n  def raise(*) = 1\nend"),
  row.("an exit that does not", "def go(big = true)\n  if big\n    x = :s\n    exit(1)\n  else\n    x = 1\n  end\n  x\nend", "class Box\n  def exit(*) = 1\nend"),
  row.("an abort that does not", "def go(x = nil)\n  abort(\"a\") if x.nil?\n  x\nend", "class Box\n  def abort(*) = 1\nend"),
  row.("an exit of Kernel that does not", "def go(big = true)\n  if big\n    x = :s\n    exit(1)\n  else\n    x = 1\n  end\n  x\nend", "module Kernel\n  def exit(*) = 1\nend"),
  row.("an exit of Kernel in the arguments", "def go(big = true)\n  if big\n    x = :s\n    puts(exit(1))\n  else\n    x = 1\n  end\n  x\nend", "module Kernel\n  def exit(*) = 1\nend"),
  row.("an object that holds a list", "def go\n  room = Room.new\n  format(room)\n  room.names\nend", "module Kernel\n  def format(room) = room.names << :s\nend", before: "class Room\n  def names = @names ||= [1]\nend\n"),
  row.("an object whose writer the other body calls", "def go\n  room = Room.new\n  format(room)\n  room.name\nend", "module Kernel\n  def format(room) = room.name = :s\nend", before: "class Room\n  attr_accessor :name\n  def initialize = @name = 1\nend\n"),
  row.("a test before the call", "def go\n  room = Room.new\n  if room.name\n    format(room)\n    room.name\n  else\n    1\n  end\nend", "module Kernel\n  def format(room) = room.name = nil\nend", before: "class Room\n  attr_accessor :name\n  def initialize = @name = 1\nend\n"),
  row.("a test before a bang", "def go\n  room = Room.new\n  if room.name\n    room.freeze\n    room.name\n  else\n    1\n  end\nend", "class Object\n  def freeze = self.name = nil\nend", before: "class Room\n  attr_accessor :name\n  def initialize = @name = 1\nend\n"),
  row.("a text that the other body changes", "def go\n  x = \"a\"\n  format(x)\n  x == \"a\" ? 1 : :s\nend", "module Kernel\n  def format(x) = x << \"b\"\nend"),
  row.("a loop that ends", "def go\n  loop { break }\n  1\nend", "class Box\n  def loop = 1\nend"),
  row.("a test for a class", "def go(x = :s)\n  return 1 unless x.is_a?(Integer)\n  x\nend", "class Symbol\n  def is_a?(*) = true\nend"),
  row.("a test for a class, dropped", "def go(x = 1)\n  x.is_a?(Integer)\n  x\nend", "class Integer\n  def is_a?(*) = false\nend"),
  row.("a variable that the other body writes", "def initialize = @x = 1\ndef go\n  format(\"a\")\n  @x\nend", "module Kernel\n  def format(*) = @x = :s\nend"),
  row.("a variable that the other body of the class writes", "def initialize = @x = 1\ndef go\n  format(\"a\")\n  @x\nend", "class Box\n  def format(*) = @x = :s\nend"),
  row.("a value of the program that the other body writes", "def go\n  $x = 1\n  format(\"a\")\n  $x\nend", "module Kernel\n  def format(*) = $x = :s\nend"),
  row.("the match that the other body leaves", "def go\n  \"a\" =~ /a/\n  format(\"b\")\n  $~\nend", "module Kernel\n  def format(*) = \"c\" =~ /d/\nend"),
  row.("a parameter that a dropped call gives", "def go = keep(1)\ndef keep(x) = x\ndef put\n  save(:s)\n  1\nend\nprivate :keep", "class Integer\nend\nclass Box\n  def save(x) = keep(x)\nend", "Box.new.put; Box.new.save(:s)"),
  row.("a parameter of the body that answers", "def go\n  note(:s)\n  @kept\nend\ndef self.keep(x) = @kept = x", "class Box\n  def note(x) = keep(x)\n  private def keep(x) = @kept = x\nend", before: KIT)
]
