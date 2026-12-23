# frozen_string_literal: true

# A local that every write gives the type of the first, read in a comparison
# with <, <=, >, >=, or between?, and written again where the checker does
# not follow it: whether the comparison narrows the local, so that the type
# the checker keeps is none of the write's.
#
#   bin/probe --checker scarp verification/locals_again/numbers.rb
KINDS = <<~RUBY
  class Other
    def self.tell = "a"
    def tell = "a"
  end
  class Third
    def self.tell = :c
    def tell = :c
  end
  class Weight
    include Comparable
    attr_reader :grams
    def initialize(grams) = @grams = grams
    def <=>(other) = grams <=> other.grams
  end
RUBY
row = lambda do |name, body, expression = "Q.new.get"|
  [name, { "probe.rb" => "#{KINDS}\nclass Q\n  def word = \"a\".dup\n  def kind(at) = [Other, Third][at]\n#{body.gsub(/^(?=.)/, "  ")}\nend\n" }, expression]
end
made = ->(first, again, rest) { "def get\n  x = #{first}\n  y = Other\n#{rest.sub("AGAIN", "[1].each { x = #{again} }").gsub(/^(?=.)/, "  ")}\nend\n" }
CASES = [
  row.("control: a text that grows", "def get\n  text = +\"\"\n  while text.length < 3\n    text += \"ab\"\n  end\n  text\nend\n"),
  row.("control: a number that grows", "def get\n  sum = 0\n  [1, 2].each { sum += 1 }\n  return 7 if sum > 5\n  sum\nend\n"),
  row.("control: a test by its class", "def get\n  x = [1, \"a\"].first\n  return 7 if x.is_a?(Symbol)\n  x\nend\n"),
  row.("a class made here, <", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x < y\nAGAIN\nx.new.tell")),
  row.("a class made here, < its name", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x < Other\nAGAIN\nx.new.tell")),
  row.("a class made here, <=", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x <= y\nAGAIN\nx.new.tell")),
  row.("a class made here, > the other way", made.("Class.new(Other)", "Class.new(Third)", "return :no unless y > x\nAGAIN\nx.new.tell")),
  row.("a class made here, its own method", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x < y\nAGAIN\nx.tell")),
  row.("a class made here, in a branch", made.("Class.new(Other)", "Class.new(Third)", "z = :no\nif x < y\n  AGAIN\n  z = x.new.tell\nend\nz")),
  row.("a class made here, in a variable of the object", "def get\n  @kind = Other\n  x = Class.new(Other)\n  return :no unless x < @kind\n  [1].each { x = Class.new(Third) }\n  x.new.tell\nend\n"),
  row.("a class by its text", made.("Object.const_get(\"Other\")", "Object.const_get(\"Third\")", "return :no unless x < Other\nAGAIN\nx.new.tell")),
  row.("a class made here, not the test's", made.("Class.new", "Class.new(Third)", "return :no unless x < y || true\nAGAIN\nx.new.tell")),
  row.("a class made here, the object", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x < y\nAGAIN\nx.new")),
  row.("a class made here, the class", made.("Class.new(Other)", "Class.new(Third)", "return :no unless x < y\nAGAIN\nx")),
  row.("a class out of a list", made.("[Other, Third].first", "[Other, Third].last", "return :no unless x <= y\nAGAIN\nx.new.tell")),
  row.("a class out of a list, by a method", made.("kind(0)", "kind(1)", "return :no unless x <= y\nAGAIN\nx.new.tell")),
  row.("a class of an object", made.("Other.new.class", "Third.new.class", "return :no unless x <= y\nAGAIN\nx.new.tell")),
  row.("a class, and a number beside it", made.("[Other, 5].first", "[Third, 5].first", "return :no unless x <= y\nAGAIN\nx.is_a?(Class) ? x.new.tell : 5")),
  row.("a superclass", made.("Other.superclass", "Third", "return :no unless x >= y\nAGAIN\nx && x.new.tell")),
  row.("a module made here", "def get\n  x = Module.new\n  y = Comparable\n  return :no if x < y\n  [1].each { x = Module.new }\n  x.class.name\nend\n"),
  row.("a number or nil", "def get\n  x = [1, nil].first\n  y = 0\n  return :no unless x && x > y\n  [1].each { x = [1, nil].last }\n  x\nend\n"),
  row.("a number or nil, not tested", "def get\n  x = [1, nil].first\n  return :no unless x.to_i > 0\n  [1].each { x = [1, nil].last }\n  x\nend\n"),
  row.("a number or a text, compared", "def get\n  x = [1, \"a\"].first\n  return :no unless x.to_s.length > 0\n  [1].each { x = [1, \"a\"].last }\n  x\nend\n"),
  row.("a number or a text, by size", "def get\n  x = [1, \"a\"].first\n  return :no unless x.size > 0\n  [1].each { x = [1, \"a\"].last }\n  x\nend\n"),
  row.("a list that may be empty, count", "def get\n  x = \"1\".split\n  return :no unless x.count > 0\n  [1].each { x = \"\".split }\n  x.first\nend\n"),
  row.("a number against a float", "def get\n  x = 1\n  return :no unless x < 1.5\n  [1].each { x = 2 }\n  x\nend\n"),
  row.("a literal between", "def get\n  x = [1, 2].first\n  return :no unless x.between?(1, 1)\n  [1].each { x = [1, 2].last }\n  x\nend\n"),
  row.("objects of the app's own", "def get\n  x = Weight.new(1)\n  y = Weight.new(2)\n  while x < y\n    x = Weight.new(3)\n  end\n  x.grams\nend\n"),
  row.("a write whose sum is wider", "def get\n  x = 1\n  y = 1.5\n  while x < 3\n    x += y\n  end\n  x\nend\n"),
  row.("a write whose sum is untyped", "def get(step = nil)\n  x = 1\n  while x < 3\n    x += step\n  end\n  x\nend\n", "Q.new.get(1.5)"),
  row.("two writes, one by a call", "def get\n  x = 1\n  while x < 3\n    x = other(x)\n  end\n  x\nend\ndef other(n) = n > 1 ? 9.5 : 2\n")
].freeze
