# A method of Ruby's own that the project answers itself: the checker reads
# the library's signature, and the project's method gives another value.
box = ->(body, before: "", after: "") { "#{before}class Box\n#{body.gsub(/^/, "  ")}\nend\n#{after}" }
row = ->(name, body, expr = "Box.new.go", before: "", after: "") { [name, box.(body, before:, after:), expr, "Box#go"] }
loud = "module Loud\n  def count = \"s\"\nend\n"
CASES = [
  row.("a def in class Array", "def go = [1, 2].count", after: "class Array\n  def count = \"s\"\nend\n"),
  row.("a def in class String", "def go = \"a\".upcase", after: "class String\n  def upcase = 1\nend\n"),
  row.("a def in a class_eval of Array", "def go = [1, 2].count", after: "Array.class_eval do\n  def count = \"s\"\nend\n"),
  row.("a define_method in a list of classes", "def go = [1, 2].count", after: "[Array, Hash].each { |each| each.class_eval { def count = \"s\" } }\n"),
  row.("an alias in class Array", "def go = [1, 2].count", after: "class Array\n  def shown = \"s\"\n  alias count shown\nend\n"),
  row.("a module prepended to Array", "def go = [1, 2].count", after: "#{loud}Array.prepend(Loud)\n"),
  row.("a module prepended in the class body", "def go = [1, 2].count", after: "#{loud}class Array\n  prepend Loud\nend\n"),
  row.("a module included ahead of Kernel", "def go = [1, 2].then { 1 }.itself.instance_of?(Integer)", after: "module Odd\n  def instance_of?(*) = \"s\"\nend\nclass Integer\n  include Odd\nend\n"),
  row.("a module extended on one list", "def go\n  xs = [1, 2]\n  xs.extend(Loud)\n  xs.count\nend", after: loud),
  row.("a refinement", "def go = [1, 2].count", before: "module Fine\n  refine Array do\n    def count = \"s\"\n  end\nend\nusing Fine\n"),
  row.("Kernel#format", "def go = format(\"%d\", 1)", after: "module Kernel\n  def format(*) = 1\nend\n"),
  row.("a def at the top", "def go = format(\"%d\", 1)", after: "def format(*) = 1\n"),
  row.("Time.now", "def go = Time.now.to_i", after: "class << Time\n  def now = Struct.new(:to_i).new(\"s\")\nend\n"),
  row.("a def on one list", "def go\n  xs = [1, 2]\n  def xs.count = \"s\"\n  xs.count\nend"),
  row.("a singleton class of one list", "def go(xs)\n  class << xs\n    def count = \"s\"\n  end\n  [1, 2].each { |each| each }\n  xs.count\nend", "Box.new.go([1])"),
  row.("a constant's own def", "ITEMS = [1, 2]\ndef ITEMS.size = \"s\"\ndef go = ITEMS.size"),
  row.("a constant's own def, by its singleton class", "ITEMS = [1, 2]\nclass << ITEMS\n  def size = \"s\"\nend\ndef go = ITEMS.size"),
  row.("a constant's own def, by define_singleton_method", "ITEMS = [1, 2]\nITEMS.define_singleton_method(:size) { \"s\" }\ndef go = ITEMS.size"),
  row.("the value goes on in a local", "def go\n  n = [1, 2].count\n  m = n\n  m\nend", after: "class Array\n  def count = \"s\"\nend\n"),
  row.("the value goes on in a variable", "def initialize\n  @n = [1, 2].count\nend\nattr_reader :n\ndef go = @n", after: "class Array\n  def count = \"s\"\nend\n"),
  row.("the value goes on in an argument", "def go = twice([1, 2].count)\ndef twice(n) = n", after: "class Array\n  def count = \"s\"\nend\n"),
  row.("a def of the project's own is_a?", "def go = [].is_a?(Array)", after: "class Array\n  def is_a?(*) = \"s\"\nend\n"),
  row.("an operator write", "def go\n  n = 1\n  n += 1\n  n\nend", after: "class Integer\n  def +(*) = \"s\"\nend\n"),
  row.("a splat", "def go = [*nil]", after: "class NilClass\n  def to_a = [5]\nend\n"),
  row.("a block given by a symbol", "def go = [[1]].map(&:rotate)", after: "class Array\n  def rotate(*) = \"s\"\nend\n"),
  row.("control: another name", "def go = [1, 2].count", after: "class Array\n  def shout = \"s\"\nend\n"),
  row.("control: the project's own class", "def go = [1, 2].count", after: "class Till\n  def count = \"s\"\nend\n"),
  row.("control: a module of the project's own class", "def go = [1, 2].count", after: "#{loud}class Till\n  include Loud\nend\n")
].freeze
