# frozen_string_literal: true

# A class below the one whose def calls a library's method, or beside a module
# that holds the def, answers the name with a body of its own: the checker reads
# the library's signature on the type above it. Each row was `::Integer` for "a".
G = "def get = hash"
CASES = [
  ["below, shown", "class Q\n  #{G}\nend\nclass R < Q\n  def hash = \"a\"\nend\n", "R.new.get"],
  ["below, attr", "class Q\n  #{G}\nend\nclass R < Q\n  attr_reader :hash\n  def initialize = @hash = \"a\"\nend\n", "R.new.get"],
  ["below, module", "module M\n  def hash = \"a\"\nend\nclass Q\n  #{G}\nend\nclass R < Q\n  include M\nend\n", "R.new.get"],
  ["below, made", "class Q\n  #{G}\nend\nclass R\n  def self.x = Class.new(Q) { def hash = \"a\" }.new\nend\n", "R.x.get"],
  ["below, struct", "class Q\n  #{G}\nend\nmodule K\n  #{G.sub("get", "got")}\nend\nTag = Struct.new(:hash) { include K }\n", "Tag.new(\"a\").got", "K#got"],
  ["module, host shown", "module K\n  #{G}\nend\nclass Q\n  include K\n  def hash = \"a\"\nend\n", "Q.new.get", "K#get"],
  ["module, host unseen", "module K\n  #{G}\nend\nclass Q\n  include K\n  attr_reader(*\"id hash\".split)\n  def initialize = @hash = \"a\"\nend\n", "Q.new.get", "K#get"],
  ["module, host loose", "module K\n  #{G}\nend\nclass Z\n  def hash = \"a\"\nend\nRow = Z\nclass Q < Row\n  include K\nend\n", "(class Q; def hash = super; end; Q.new.get)", "K#get"],
  ["class side below", "class Q\n  def self.get = hash\nend\nclass R < Q\n  def self.hash = \"a\"\nend\n", "R.get", "Q.get"],
  ["class side unseen", "class Q\n  class << self\n    attr_reader(*\"id hash\".split)\n  end\n  @hash = \"a\"\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["class side extend made", "class Q\n  extend(Module.new { def hash = \"a\" })\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["class side extend hook", "module A\n  def hash = \"a\"\nend\nmodule B\n  def self.included(base) = base.extend(A)\nend\nclass Q\n  include B\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["class side name", "class Row\n  def self.make(n) = define_singleton_method(n) { 1 }\n  make(\"name\")\nend\nclass Q < Row\n  def self.get = name\nend\n", "Q.get", "Q.get"],
  ["rescued", "class E < StandardError\n  def message = 1\nend\nclass Q\n  def get\n    raise E\n  rescue => e\n    e.message\n  end\nend\n", "Q.new.get"],
  ["rescued, attr", "class E < StandardError\n  attr_reader(*\"message id\".split)\n  def initialize = @message = 1\nend\nclass Q\n  def get\n    raise E\n  rescue => e\n    e.message\n  end\nend\n", "Q.new.get"],
  ["param project type", "class Row\n  attr_reader(*\"id hash\".split)\n  def initialize = @hash = \"a\"\nend\nclass Q\n  def get = one(Row.new)\n  private\n  def one(row) = row.hash\nend\n", "Q.new.get"],
  ["lib subclass", "class L < Array\n  attr_reader(*\"id size\".split)\n  def initialize = @size = \"a\"\nend\nclass Q\n  def get = L.new.size\nend\n", "Q.new.get"],
  ["object typed", "class Row\n  def ==(o) = \"a\"\nend\nclass Q\n  def get = Row.new == 1\nend\n", "Q.new.get"],
  ["kernel format", "class Row\n  attr_reader(*\"id format\".split)\n  def initialize = @format = 1\nend\nclass Q < Row\n  def get = format(\"a\")\nend\n", "Class.new(Q) { def format(*) = 1 }.new.get"],
]
CASES.concat([
  ["own, picked module", "module A\n  def x = \"a\"\nend\nmodule Pick\n  def self.it = A\nend\nclass P\n  def x = 1\n  def get = x\nend\nclass Q < P\n  include Pick.it\nend\n", "Q.new.get", "P#get"],
  ["own, const module", "module A\n  def x = \"a\"\nend\nB = A\nclass P\n  def x = 1\n  def get = x\nend\nclass Q < P\n  include B\nend\n", "Q.new.get", "P#get"],
  ["prepend named", "module A\n  def hash = \"a\"\nend\nclass Q\n  prepend A\n  def get = hash\nend\n", "Q.new.get"],
  ["prepend named list", "module A\n  attr_reader(*\"id hash\".split)\nend\nclass Q\n  prepend A\n  def initialize = @hash = \"a\"\n  def get = hash\nend\n", "Q.new.get"],
  ["prepend of a library's", "class Q\n  prepend Comparable\n  def get = hash\nend\n", "Q.new.get"],
  ["map symbol", "class Row\nend\nclass Sub < Row\n  def to_s = nil\nend\nclass Q\n  def get = [Row.new, Sub.new].map(&:to_s)\nend\n", "Q.new.get.last.nil? ? [nil] : []"],
  ["map symbol, same line class", "class Row\n  def rows = [self].map(&:to_s)\nend\nclass Sub < Row\n  def to_s = nil\nend\n", "Sub.new.rows", "Row#rows"],
])
