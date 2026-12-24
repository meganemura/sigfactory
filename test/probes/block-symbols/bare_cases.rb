# frozen_string_literal: true

# `requests.map(&:method)` asks each request for its `method`, with no
# argument: Ruby's own raises there, and so do `send` and `define_method`.
# Beside a call that hands a block two values, or a method of the app's own,
# the name counts. In the form of bin/probe.
BOX = "class Box\n  def size = 1\n  def put(size) = @size = size\nend\nBox.new.put(1)\nclass Request\n  def initialize(all) = @all = all\nend\n"
CASES = [
  ["right, a map", "#{BOX}Ask = Struct.new(:method)\n[Ask.new(\"get\")].map(&:method).uniq\n", "Box.new.size", "Box#size"],
  ["an argument of a method that no def calls", "#{BOX}Ask = Struct.new(:method)\n[Ask.new(\"get\")].map(&:method).uniq\n", "Box.new.put(1)", "Box#put"],
  ["right, on a hash", "#{BOX}{ a: 1 }.map(&:hash)\n[1].each(&:itself)\n[[Box, :size]].each { |on, name| on }\n", "Box.new.size", "Box#size"],
  ["two values", "#{BOX}class Rows\n  include Enumerable\n  def each = yield(Box, :size, -> { :odd })\nend\nRows.new.each(&:define_method)\n", "Box.new.size", "Box#size"],
  ["two values through a map of Enumerable", "#{BOX}class Rows\n  include Enumerable\n  def each = yield(Box, :size, -> { :odd })\nend\nRows.new.map(&:define_method)\n", "Box.new.size", "Box#size"],
  ["a map of its own", "#{BOX}class Rows\n  def map = yield(Box, :size, -> { :odd })\nend\nRows.new.map(&:define_method)\n", "Box.new.size", "Box#size"],
  ["a define_method of its own", "#{BOX}class Late\n  def define_method = Box.class_eval(\"def size = :odd\")\nend\n[Late.new].map(&:define_method)\n", "Box.new.size", "Box#size"],
  ["a sequence of instructions", "#{BOX}[RubyVM::InstructionSequence.compile(\"class Box; def size = :odd; end\")].map(&:eval)\n", "Box.new.size", "Box#size"],
  ["each_with_index", "#{BOX}class Late < Module\n  def initialize = nil\nend\n[Box].each_with_object(Module.new { def size = :odd }).each(&:prepend)\n", "Box.new.size", "Box#size"],
  ["a hash of pairs", "#{BOX}{ Box => Module.new { def size = :odd } }.each_pair(&:prepend)\n", "Box.new.size", "Box#size"],
  ["each on a hash of pairs", "#{BOX}{ Box => Module.new { def size = :odd } }.each(&:prepend)\n", "Box.new.size", "Box#size"],
  ["inject", "#{BOX}[Box, Module.new { def size = :odd }].inject(&:prepend)\n", "Box.new.size", "Box#size"],
  ["then with a splat of its own", "#{BOX}[[Box, Module.new { def size = :odd }]].each { |pair| pair.first.then { |on| on.prepend(pair.last) } }\n[1].map(&:prepend) if false\n", "Box.new.size", "Box#size"]
].freeze
