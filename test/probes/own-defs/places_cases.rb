# frozen_string_literal: true

# A list that a def changes which stands in no plain place of a class body, or
# that another such def reads.
CASES = {
  "a struct's block" => ["Q = Struct.new(:a) do\n  def get = (x = [\"a\"]; x << 1; x.last)\nend\n", "Q.new(1).get", "Q#get"],
  "a def that is written twice" => ["class Q\n  def get = (x = [\"a\"]; x << 1; x.last)\nend\nclass Q\n  def get = (x = [\"a\"]; x << 2; x.last)\nend\n", "Q.new.get", "Q#get"],
  "the first of two" => ["class Q\n  def get = (x = [\"a\"]; x << 1; x.last)\n  if false\n    def get = \"b\"\n  end\nend\n", "Q.new.get", "Q#get"],
  "module_function" => ["module Q\n  module_function\n\n  def get = (x = [\"a\"]; x << 1; x.last)\nend\n", "Q.get", "Q.get"],
  "a private class method" => ["class Q\n  def self.get = (x = [\"a\"]; add(x); x.last)\n  def self.add(list) = list << 1\n  private_class_method :add\nend\n", "Q.get", "Q.get"],
  "what a private one gives" => ["class Q\n  def self.get = (x = [\"a\"]; y = same(x); y << 1; x.last)\n  def self.same(list) = list\n  private_class_method :same\nend\n", "Q.get", "Q.get"],
  "another class's" => ["class P\n  def self.add(list) = list << 1\nend\nclass Q\n  def self.get = (x = [\"a\"]; P.add(x); x.last)\nend\n", "Q.get", "Q.get"],
  "a block of one" => ["class Q\n  def self.get = (x = [\"a\"]; each_one(x) { |list| list << 1 }; x.last)\n  def self.each_one(list) = yield(list)\nend\n", "Q.get", "Q.get"],
  "a variable of the class" => ["class Q\n  @kept = [\"a\"]\n  def self.add = @kept << 1\n  def self.get = @kept.last\nend\n", "(Q.add; Q.get)", "Q.get"],
  "a memo of the class" => ["class Q\n  def self.kept = @kept ||= [\"a\"]\n  def self.get = (y = kept; y << 1; kept.last)\nend\n", "Q.get", "Q.get"],
  "a memo another text changes" => [{ "probe.rb" => "require_relative \"other\"\nclass Q\n  def self.kept = @kept ||= [\"a\"]\n  def self.get = kept.last\nend\n", "other.rb" => "class P\n  def self.add = Q.kept << 1\nend\n" }, "(P.add; Q.get)", "Q.get"],
  "a variable changed from class_eval" => ["class Q\n  def initialize = @kept = [\"a\"]\n  def get = @kept.last\nend\nQ.class_eval do\n  def add = @kept << 1\nend\n", "(q = Q.new; q.add; q.get)", "Q#get"],
  "a variable changed under a condition" => ["class Q\n  def initialize = @kept = [\"a\"]\n  def get = @kept.last\n  if true\n    def add = @kept << 1\n  end\nend\n", "(q = Q.new; q.add; q.get)", "Q#get"],
  "a variable changed by the first of two" => ["class Q\n  def initialize = @kept = [\"a\"]\n  def get = @kept.last\n  def add = @kept << 1\n  if false\n    def add = nil\n  end\nend\n", "(q = Q.new; q.add; q.get)", "Q#get"],
  "a variable changed from a struct's block" => ["Q = Struct.new(:a) do\n  def kept = @kept ||= [\"a\"]\n  def get = (kept << 1; @kept.last)\nend\n", "Q.new(1).get", "Q#get"],
  "a hash of the class's own object" => ["class Q\n  class << self\n    def get = (h = { a: 1 }; fill(h); h[:a])\n\n    private\n\n    def fill(row) = row[:a] = \"b\"\n  end\nend\n", "Q.get", "Q.get"],
  "a module in a class" => ["class Q\n  module Parts\n    def self.get = (x = [\"a\"]; x << 1; x.last)\n  end\nend\n", "Q::Parts.get", "Q::Parts.get"],
  "nothing changes" => ["class Q\n  def self.get = (x = [\"a\"]; y = x.size; x.last)\nend\n", "Q.get", "Q.get"],
  "nothing changes, a variable" => ["class Q\n  def initialize = @kept = \"a\"\n  def get = @kept.upcase\n  def self.made = (x = [1]; x << 2; new)\nend\n", "Q.new.get", "Q#get"]
}.map { |name, (text, run, key)| [name, text, run, key] }.freeze
