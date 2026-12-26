# Where a method of Ruby's own gives what a method of the project's gives: the
# operators of a number through coerce, an enumerator's size, an error's message.
ID = "class Id\n  def coerce(other) = [self, self]\n  def <=>(o) = :lt\n  def <(o) = :less\n  def &(o) = :and\nend\n"
BROKEN = "class Broken < StandardError\n  def to_s = :broken\nend\n"
CASES = [
  ["coerce, <=>", "#{ID}class Go\n  def go = 1 <=> Id.new\nend\n", "Go.new.go", "Go#go"],
  ["coerce, less", "#{ID}class Go\n  def go = 1 < Id.new\nend\n", "Go.new.go", "Go#go"],
  ["coerce, and", "#{ID}class Go\n  def go(x) = 1 & x\nend\n", "Go.new.go(Id.new)", "Go#go"],
  ["coerce, control", "#{ID}class Go\n  def go = 1 <=> 2\nend\n", "Go.new.go", "Go#go"],
  ["coerce, array", "#{ID}class Go\n  def go = [Id.new] <=> [Id.new]\nend\n", "Go.new.go", "Go#go"],
  ["coerce, array control", "class Go\n  def go = [1] <=> [2]\nend\n", "Go.new.go", "Go#go"],
  ["size of an enumerator", "class Docs\n  include Enumerable\n  def each\n    yield 1\n  end\n  def size = :many\n  def label = to_enum(:each) { size }.size\nend\n", "Docs.new.label", "Docs#label"],
  ["message, to_s of its own", "class Broken < StandardError\n  def to_s = :broken\n  def label = message\nend\n", "Broken.new.label", "Broken#label"],
  ["message, self below", "class Base < StandardError\n  def label = message\nend\nclass Low < Base\n  def to_s = :broken\nend\n", "Low.new.label", "Base#label"],
  ["message, rescue any", "#{BROKEN}class Go\n  def go\n    raise Broken\n  rescue => e\n    e.message\n  end\nend\n", "Go.new.go", "Go#go"],
  ["message, rescue one", "#{BROKEN}class Go\n  def go\n    raise Broken\n  rescue Broken => e\n    e.message\n  end\nend\n", "Go.new.go", "Go#go"],
  ["message, control, other line", "#{BROKEN}class Go\n  def go\n    raise ArgumentError, \"a\"\n  rescue ArgumentError => e\n    e.message\n  end\nend\n", "Go.new.go", "Go#go"],
  ["message, defined by name", "class Broken < StandardError\n  define_method(:to_s) { :broken }\n  def label = message\nend\n", "Broken.new.label", "Broken#label"],
  ["message, module", "module Says\n  def to_s = :broken\nend\nclass Broken < StandardError\n  include Says\n  def label = message\nend\n", "Broken.new.label", "Broken#label"],
  ["message, control, plain", "class Broken < StandardError\n  def label = message\nend\n", "Broken.new.label", "Broken#label"],
  ["message, control, other class", "class Card\n  def to_s = \"c\"\nend\nclass Broken < StandardError\n  def label = message\nend\n", "Broken.new.label", "Broken#label"],
].freeze
