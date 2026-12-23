# frozen_string_literal: true

# A text that spells the name of new runs an initialize with no call of new for
# the checker to report: a method object, a send, an alias, a delegator.
base = "class C\n  def initialize(a, b)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1, 2)\nend\n"
CASES = [
  ["control", base, "C.new(1, 2).a", "C#a"],
  ["M1 public_send new", "#{base}def make(k, x) = k.public_send(:new, x, 0)\n", "make(C, \"s\").a", "C#a"],
  ["M2 public_method", "#{base}def make(k, x) = k.public_method(:new).call(x, 0)\n", "make(C, \"s\").a", "C#a"],
  ["M3 on the constant", "#{base}def make(x) = C.method(:new).call(x, 0)\n", "make(\"s\").a", "C#a"],
  ["M4 on the constant, block", "#{base}def make(x) = [x].each_with_index.map(&C.method(:new)).first\n", "make(\"s\").a", "C#a"],
  ["M5 a string", "#{base}def make(x) = C.method(\"new\").call(x, 0)\n", "make(\"s\").a", "C#a"],
  ["M6 def_delegator", "#{base}require \"forwardable\"\nclass F\n  extend Forwardable\n  def_delegator :C, :new, :make\nend\n", "F.new.make(\"s\", 0).a", "C#a"],
  ["M7 def_delegators and a call", "#{base}require \"forwardable\"\nclass F\n  extend Forwardable\n  def_delegators :C, :new\nend\ndef make(f, x) = f.new(x, 0)\n", "make(F.new, \"s\").a", "C#a"],
  ["M8 alias in the singleton class", "#{base}class C\n  class << self\n    alias make new\n  end\nend\ndef make(x) = C.make(x, 0)\n", "make(\"s\").a", "C#a"],
  ["M9 singleton_class.alias_method", "#{base}C.singleton_class.alias_method(:make, :new)\ndef make(x) = C.make(x, 0)\n", "make(\"s\").a", "C#a"],
  ["M10 a symbol block", "#{base}def make(x) = [[C, x, 0]].each_entry.map { |k, *r| r.unshift(k).then { |s| :new.to_proc.call(*s) } }.first\n", "make(\"s\").a", "C#a"],
  ["M12 instance_method bound", "#{base}def make(x) = Class.instance_method(:new).bind_call(C, x, 0)\n", "make(\"s\").a", "C#a"],
  ["M13 instance_method initialize", "#{base}def make(x) = C.instance_method(:initialize).bind_call(C.allocate, x, 0)\n", "C.allocate.tap { C.instance_method(:initialize).bind_call(_1, \"s\", 0) }.a", "C#a"],
  ["M15 public_send with a splat", "#{base}def make(k, x) = k.public_send(:new, *x)\n", "make(C, [\"s\", 0]).a", "C#a"],
  ["M16 __send__", "#{base}def make(k, x) = k.__send__(:new, x, 0)\n", "make(C, \"s\").a", "C#a"],
  ["M17 allocate and initialize", "#{base}def make(k, x) = k.allocate.tap { |c| c.send(:initialize, x, 0) }\n", "make(C, \"s\").a", "C#a"],
  ["M18 enum_for", "#{base}def make(k, x) = k.enum_for(:new, x, 0).each {}\n", "make(C, \"s\").a", "C#a"],
  ["M19 a kept method object", "#{base}MAKE = C.method(:new)\ndef make(x) = MAKE.(x, 0)\n", "make(\"s\").a", "C#a"],
  ["M20 a list of names", "#{base}def make(k, x) = %i[new].map { |n| k.method(n).call(x, 0) }.first\n", "make(C, \"s\").a", "C#a"],
  ["N1 curry of new", "#{base}def make(k) = k.method(:new).curry(2)\n", "make(C)[\"s\"][0].a", "C#a"],
  ["N2 method new call", "#{base}def make(k, x) = k.method(:new).call(x, 0)\n", "make(C, \"s\").a", "C#a"],
  ["N3 method new to_proc", "#{base}def make(k, x) = [[x, 0]].map { |p| k.method(:new).to_proc.call(*p) }.first\n", "make(C, \"s\").a", "C#a"],
  ["N7 unnamed keyword rest, new", "class C\n  def initialize(a:)\n    @a = a\n  end\n  def a = @a\n  def self.all(**) = new(**)\n  def self.go = new(a: 1)\nend\n", "C.all(a: \"s\").a", "C#a"]
].freeze
