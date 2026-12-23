# frozen_string_literal: true

# Run with --env SIGFACTORY_RECORD_RESULTS=1. The second key of each hash has no type, so the checker says
# nothing of the whole, and the first key keeps its printed type alone. The value is one whose printed type
# may leave a part out: a variable that something else writes, a constant written twice, a call whose answer
# depends on more than its name.
# [name, code beside the def, the def's lines before the hash, the value, how it is asked]
VALUES = [
  ["control: a literal", "", "", "1", "Q.new.row(:x)"],
  ["control: a call", "def n = 1", "", "n", "Q.new.row(:x)"],
  ["control: a call on a constant", "def self.n = 1", "", "Q.n", "Q.new.row(:x)"],
  ["a variable written by another method", "def initialize = @n = 1\n  def put(v) = @n = v", "", "@n", "q = Q.new; q.put(:b); q.row(1)"],
  ["a variable written by a name", "def initialize = @n = 1", "instance_variable_set(:@n, x)\n    ", "@n", "Q.new.row(:b)"],
  ["a variable written in a block of another", "def initialize = @n = 1", "tap { @n = x }\n    ", "@n", "Q.new.row(:b)"],
  ["a variable tested, then written", "attr_writer :n\n  def wipe = @n = nil", "return { a: 1, b: x } unless @n\n    wipe\n    ", "@n", "q = Q.new; q.n = 1; q.row(1)"],
  ["a reader tested, then written", "attr_accessor :n\n  def wipe = @n = nil\n  def initialize = @n = 1", "return { a: 1, b: x } unless n\n    wipe\n    ", "n", "Q.new.row(1)"],
  ["a variable that nothing writes", "", "", "@n", "Q.new.row(1)"],
  ["a constant written twice", "N = 1\n  remove_const(:N)\n  N = :b", "", "N", "Q.new.row(1)"],
  ["a constant set by a name", "N = 1\n  send(:remove_const, :N)\n  const_set(:N, :b)", "", "N", "Q.new.row(1)"],
  ["a constant of a child", "N = 1", "", "self.class::N", "Class.new(Q) { const_set(:N, :b) }.new.row(1)"],
  ["a constant with an or", "N ||= nil\n  N2 = N || :b", "", "N2", "Q.new.row(1)"],
  ["a call a child of the app answers", "def n = 1\nend\nclass R < Q\n  def n = :b", "", "n", "R.new.row(1)"],
  ["a call with a rest", "def n(*a) = a.first", "", "n", "Q.new.row(1)"],
  ["a call that gives its block's value", "def n = block_given? ? 1 : :b", "", "n", "Q.new.row(1)"],
  ["a call through method_missing", "def method_missing(name, *) = name\n  def respond_to_missing?(*) = true", "", "zip", "Q.new.row(1)"],
  ["a call on a list", "def initialize = @a = [1]\n  def add(v) = @a << v", "", "@a.last", "q = Q.new; q.add(:b); q.row(1)"],
  ["the first of a list with no type", "", "", "[x].first", "Q.new.row(:b)"],
  ["the first of a mixed list", "", "", "[1, x].last", "Q.new.row(:b)"],
  ["a local with two writes", "", "n = 1\n    n = x if x\n    ", "n", "Q.new.row(:b)"],
  ["a local written in a loop", "", "n = 1\n    2.times { n = x }\n    ", "n", "Q.new.row(:b)"],
  ["a local with a test", "", "n = x\n    n = 1 if n.nil?\n    ", "n", "Q.new.row(:b)"],
  ["an or", "", "", "x || 1", "Q.new.row(:b)"],
  ["an and", "", "", "x && 1", "Q.new.row(false)"],
  ["a case", "", "", "(case x when 1 then 1 else x end)", "Q.new.row(:b)"],
  ["a rescue", "", "", "(Integer(x) rescue x)", "Q.new.row(:b)"],
  ["a max of no type", "", "", "[1, x].max_by(&:to_s)", "Q.new.row(:b)"],
  ["Integer's + of no type", "", "", "1 + x", "Q.new.row(1.5)"],
  ["Integer's coerce", "", "", "2 * x", "Q.new.row(2r)"],
  ["a format", "", "", "\"\#{x}\"", "Q.new.row(:b)"],
  ["a format, frozen by name", "", "", "\"\#{x}\".to_sym", "Q.new.row(:b)"],
  ["an address of a call", "def n(k = 1) = k", "", "n(x)", "Q.new.row(:b)"],
  ["a tap", "", "", "1.then { x }", "Q.new.row(:b)"],
  ["a write in the value", "", "", "(@m = x)", "Q.new.row(:b)"],
  ["an or-write in the value", "", "", "(@m ||= x)", "Q.new.row(:b)"],
  ["a safe call", "def initialize = @n = nil\n  attr_writer :n", "", "@n&.to_s", "Q.new.row(1)"],
  ["not", "", "", "!x", "Q.new.row(1)"],
  ["defined", "", "", "defined?(x)", "Q.new.row(1)"],
  ["another record's key", "def other = { a: 1, c: \"a\" }", "", "other[:a]", "Q.new.row(1)"],
  ["another record's missing key", "def other = { a: 1, c: \"a\" }", "", "other[:zip]", "Q.new.row(1)"],
  ["another method's record", "def other = { a: 1, c: \"a\" }", "", "other", "Q.new.row(1)"],
  ["super", "def zed = 1\nend\nclass R < Q\n  def zed = :b\n  def other = 1", "", "zed", "R.new.row(1)"],
  ["a global", "", "$n = x\n    ", "$n", "Q.new.row(:b)"],
  ["a match", "", "x.to_s =~ /b/\n    ", "$~", "Q.new.row(:c)"],
  ["a class variable", "@@n = 1\n  def put(v) = @@n = v", "", "@@n", "q = Q.new; q.put(:b); q.row(1)"],
  ["a class's own class", "", "", "self.class", "Class.new(Q).new.row(1)"],
  ["a method of nil", "", "", "nil.to_a", "Q.new.row(1)"],
  ["a file", "", "", "__FILE__", "Q.new.row(1)"]
].freeze
CASES = VALUES.flat_map do |name, more, before, value, asked|
  text = "class Q\n  #{more}\nend\nclass Q\n  def row(x)\n    #{before}{ a: #{value}, b: x }\n  end\nend\n"
  [[name, text, asked, "Q#row"], ["#{name}, read", text.sub(/end\n\z/, "  def run(x) = row(x)[:a]\nend\n"), asked.sub(/\.row\(/, ".run("), "Q#run"]]
end.freeze
