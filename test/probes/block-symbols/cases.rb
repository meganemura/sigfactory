# frozen_string_literal: true

# A value made a block may be the name of a method that defines others:
# `Box.hand(Box, :size, code, &name)` runs `Box.define_method(:size, code)`
# where `name` holds :define_method. Each way to hold one, and the values that
# are no such name, whose types stay. In the form of bin/probe.
BOX = "class Box\n  def size = 1\n  def self.hand(*all) = yield(*all)\nend\n"
D = "Box, :size, -> { :odd }"
WAYS = [
  ["literal symbol block", BOX + "Box.hand(#{D}, &:define_method)\n", "Box.new.size", "Box#size"],
  ["literal through a parameter", BOX + "def go(n) = Box.hand(#{D}, &n)\ngo(:define_method)\n", "Box.new.size", "Box#size"],
  ["literal through a local", BOX + "n = :define_method\nBox.hand(#{D}, &n)\n", "Box.new.size", "Box#size"],
  ["literal through an ivar", BOX + "class K\n  def initialize(n) = @n = n\n  def go = Box.hand(#{D}, &@n)\nend\nK.new(:define_method).go\n", "Box.new.size", "Box#size"],
  ["literal through a constant", BOX + "N = :define_method\nBox.hand(#{D}, &N)\n", "Box.new.size", "Box#size"],
  ["string to_sym", BOX + "Box.hand(#{D}, &'define_method'.to_sym)\n", "Box.new.size", "Box#size"],
  ["computed inline", BOX + "Box.hand(#{D}, &%w[define_ method].join.to_sym)\n", "Box.new.size", "Box#size"],
  ["dsym", BOX + "x = 'method'\nBox.hand(#{D}, &:\"define_\#{x}\")\n", "Box.new.size", "Box#size"],
  ["computed through a parameter", BOX + "def go(n) = Box.hand(#{D}, &n)\ngo(%w[define_ method].join.to_sym)\n", "Box.new.size", "Box#size"],
  ["computed through a local", BOX + "n = %w[define_ method].join.to_sym\nBox.hand(#{D}, &n)\n", "Box.new.size", "Box#size"],
  ["computed through an ivar", BOX + "class K\n  def initialize(n) = @n = n\n  def go = Box.hand(#{D}, &@n)\nend\nK.new(%w[define_ method].join.to_sym).go\n", "Box.new.size", "Box#size"],
  ["computed through a constant", BOX + "N = %w[define_ method].join.to_sym\nBox.hand(#{D}, &N)\n", "Box.new.size", "Box#size"],
  ["to_proc of a computed one", BOX + "%w[define_ method].join.to_sym.to_proc.call(#{D})\n", "Box.new.size", "Box#size"],
  ["found among the methods", BOX + "Box.hand(#{D}, &Module.private_instance_methods.concat(Module.public_instance_methods).grep(/\\Adefine_m/).first)\n", "Box.new.size", "Box#size"],
  ["in a filled hash", BOX + "{ Box => Module.new { def size = :odd } }.each_pair(&%w[pre pend].join.to_sym)\n", "Box.new.size", "Box#size"],
  ["a computed name that defines nothing here", BOX + "[1].map(&%w[to_ s].join.to_sym)\n", "Box.new.size", "Box#size"],
  ["a keyword", BOX + "def go(by:) = Box.hand(#{D}, &by)\ngo(by: :define_method)\n", "Box.new.size", "Box#size"],
  ["a keyword's default", BOX + "def go(by: :define_method) = Box.hand(#{D}, &by)\ngo\n", "Box.new.size", "Box#size"],
  ["written after nil", BOX + "class K\n  def initialize = @n = nil\n  def set = @n ||= :define_method\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.set\nk.go\n", "Box.new.size", "Box#size"],
  ["a writer of an accessor", BOX + "class K\n  attr_accessor :n\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.n = :define_method\nk.go\n", "Box.new.size", "Box#size"],
  ["a writer that is sent", BOX + "class K\n  attr_writer :n\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.public_send(\"\#{'n'}=\", :define_method)\nk.go\n", "Box.new.size", "Box#size"],
  ["accessors of names in a list", BOX + "class K\n  attr_accessor(*%i[n])\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.n = :define_method\nk.go\n", "Box.new.size", "Box#size"],
  ["instance_variable_set", BOX + "class K\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.instance_variable_set(:@n, :define_method)\nk.go\n", "Box.new.size", "Box#size"],
  ["instance_variable_set, sent", BOX + "class K\n  def go = Box.hand(#{D}, &@n)\nend\nk = K.new\nk.send(:instance_variable_set, :\"@\#{'n'}\", :define_method)\nk.go\n", "Box.new.size", "Box#size"],
  ["the own block, given another value", BOX + "def go(&run)\n  run = :define_method\n  Box.hand(#{D}, &run)\nend\ngo { }\n", "Box.new.size", "Box#size"],
  ["the own block, or a name", BOX + "def go(&run)\n  run ||= :define_method\n  Box.hand(#{D}, &run)\nend\ngo\n", "Box.new.size", "Box#size"],
  ["a branch", BOX + "def go(x) = Box.hand(#{D}, &(x ? :define_method : nil))\ngo(1)\n", "Box.new.size", "Box#size"],
  ["a lambda that gives one", BOX + "by = ->(x) { x }\nBox.hand(#{D}, &by[:define_method])\n", "Box.new.size", "Box#size"],
  ["a lambda left early", BOX + "by = ->(x) { return :define_method if x; ->(y) { y } }\nBox.hand(#{D}, &by[1])\n", "Box.new.size", "Box#size"],
  ["a call by a method object", BOX + "def go(n) = Box.hand(#{D}, &n)\nmethod(:go).call(:define_method)\n", "Box.new.size", "Box#size"],
  ["a call by super", BOX + "class A\n  def go(n) = Box.hand(#{D}, &n)\nend\nclass B < A\n  def go(n) = super(:define_method)\nend\nB.new.go(1)\n", "Box.new.size", "Box#size"],
  ["a splat", BOX + "def go(a, n) = Box.hand(#{D}, &n)\ngo(*[1, :define_method])\n", "Box.new.size", "Box#size"],
  ["a block's parameter", BOX + "[:define_method].each { |n| Box.hand(#{D}, &n) }\n", "Box.new.size", "Box#size"],
  ["instance_exec on several values", BOX + "Object.new.instance_exec(#{D}, &:define_method)\n", "Box.new.size", "Box#size"],
  ["instance_exec on several values, computed", BOX + "Object.new.instance_exec(#{D}, &%w[define_ method].join.to_sym)\n", "Box.new.size", "Box#size"],
  ["the proc through a symbol", BOX + "%w[define_ method].join.to_sym.then(&:to_proc).call(#{D})\n", "Box.new.size", "Box#size"],
  ["the proc through a send", BOX + "%w[define_ method].join.to_sym.send(:to_proc).call(#{D})\n", "Box.new.size", "Box#size"],
  ["a send, by a computed name", BOX + "Box.hand(Box, :define_method, :size, -> { :odd }, &%w[se nd].join.to_sym)\n", "Box.new.size", "Box#size"],
].freeze

# The values below are no such name, so size keeps its type.
KEPT = [
  ["the own block", BOX + "def go(&run) = Box.hand(1, &run)\ngo { 2 }\n", "Box.new.size", "Box#size"],
  ["the own block, kept", BOX + "class K\n  def initialize(&run) = @run = run\n  def go = Box.hand(1, &@run)\nend\nK.new { 2 }.go\n", "Box.new.size", "Box#size"],
  ["a block that ||= fills", BOX + "def go(&run)\n  run ||= proc { 1 }\n  Box.hand(1, &run)\nend\ngo\n", "Box.new.size", "Box#size"],
  ["a name of another method", BOX + "def go(by) = [1].map(&by)\ngo(:to_s)\n", "Box.new.size", "Box#size"],
  ["a method object", BOX + "[1].each(&method(:puts))\n", "Box.new.size", "Box#size"],
  ["a lambda that gives a lambda", BOX + "by = ->(x) { ->(y) { x } }\nBox.hand(1, &by[2])\n", "Box.new.size", "Box#size"],
].freeze

CASES = [*WAYS, *KEPT].freeze
