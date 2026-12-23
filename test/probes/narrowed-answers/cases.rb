# frozen_string_literal: true

# The checkers narrow a value by the answer of `===`, `nil?`, and `!`, whichever
# class gives it. A class of the project's own that answers one itself lets
# through a value of another class. The answer to `==` narrows too, but the
# class that has its own stays in the union.
own = ->(body, run, go = 'Q.new.run("s")') { ["class F\n#{body}\nend\nclass Q\n#{run}\nend\n", go, "Q#run"] }
kase = "  def run(x)\n    case x\n    when F then x\n    else 1\n    end\n  end"
two = 'Q.new.go(true)'
CASES = [
  ["own === def self", *own.("  def self.===(_o) = true", kase)],
  ["own === define", *own.("  define_singleton_method(:===) { |_o| true }", kase)],
  ["own === called", *own.("  def self.===(_o) = true", "  def run(x) = F === x ? x : 1")],
  ["own === in", *own.("  def self.===(_o) = true", "  def run(x)\n    case x\n    in F then x\n    else 1\n    end\n  end")],
  ["own === rescue", *own.("  def self.===(_o) = true", "  def run(x)\n    Integer(x)\n  rescue F => e\n    e\n  end")],
  ["own === is module", "module M\n  def self.===(_o) = true\nend\nclass Q\n#{kase.sub("F", "M")}\nend\n", 'Q.new.run("s")', "Q#run"],
  ["own === on a value", "class F\n  def ===(_o) = true\nend\nclass Q\n  F1 = F.new\n#{kase.sub("F", "F1")}\nend\n", 'Q.new.run("s")', "Q#run"],
  ["own == on the class", *own.("  def self.==(_o) = true", "  def run(x) = F == x ? x : 1")],
  ["own == nil", *own.("  def ==(_o) = true", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = x == nil ? x : 1", two)],
  ["own != nil", *own.("  def !=(_o) = false", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = x != nil ? 1 : x", two)],
  ["own == literal", *own.("  def ==(_o) = true", "  def go(b) = run(b ? F.new : :a)\n  private def run(x) = x == :a ? x : 1", two)],
  ["own nil?", *own.("  def nil? = true", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = x.nil? ? x : 1", two)],
  ["own nil? in a module", "module N\n  def nil? = true\nend\n" + own.("  include N", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = x.nil? ? x : 1", two)[0], two, "Q#run"],
  ["own !", *own.("  def ! = true", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = !x ? x : 1", two)],
  ["own ! by not", *own.("  def ! = true", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = (not x) ? x : 1", two)],
  ["own ! by define", *own.("  define_method(:!) { true }", "  def go(b) = run(b ? F.new : nil)\n  private def run(x) = !x ? x : 1", two)],
  ["own <", *own.("  def self.<(_o) = true", "  def go(b) = run(b ? F : String)\n  private def run(x) = x < Numeric ? x : 1", two)],
  ["own <=", *own.("  def self.<=(_o) = true", "  def go(b) = run(b ? F : String)\n  private def run(x) = x <= Numeric ? x : 1", two)],
  ["own is_a? on a value with no type", "class P\n  def is_a?(_) = true\nend\nclass Q\n  def run(x = P.new) = x.is_a?(String) ? x : \"n\"\nend\n", "Q.new.run.equal?(1) ? \"n\" : 1", "Q#run"],
  ["missing is_a?", "class P < BasicObject\n  def method_missing(name, *) = name == :is_a?\nend\nclass Q\n  def run(x = P.new) = x.is_a?(String) ? x : \"n\"\nend\n", "Q.new.run.equal?(1) ? \"n\" : 1", "Q#run"],
  ["missing nil?", "class P < BasicObject\n  def method_missing(name, *) = name == :nil?\nend\nclass Q\n  def run(x = P.new) = x.nil? ? x : \"n\"\nend\n", "Q.new.run.equal?(1) ? \"n\" : 1", "Q#run"],
  ["missing is_a? in a module", "module Ask\n  def method_missing(name, *) = name == :is_a?\nend\nclass P < BasicObject\n  include ::Ask\nend\nclass Q\n  def run(x = P.new) = x.is_a?(String) ? x : \"n\"\nend\n", "Q.new.run.equal?(1) ? \"n\" : 1", "Q#run"],
  ["plain nil?", "class Q\n  def go(b) = run(b ? 1 : nil)\n  private def run(x) = x.nil? ? 2 : x\nend\n", "Q.new.go(true)", "Q#run"]
].freeze
