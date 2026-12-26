# frozen_string_literal: true

# A list that a local takes by `||=` or `&&=`, and that another method then
# adds to: the write counts for the change as a plain one does.
whole = ->(body) { "class Q\n  def get(given = nil)\n#{body.gsub(/^/, "    ")}\n  end\n  def add(all) = all << \"s\"\nend\nQ.new.get\n" }
WRITES = ["all ||= [1]", "all = nil\nall ||= [1]", "all = given\nall ||= [1]", "all = true\nall &&= [1]", "all = nil\n1.times { all ||= [1] }", "one = [1]\nall ||= one", "all ||= Array.new(1) { 1 }", "all ||= [2, 1].sort"].freeze
CHANGES = ["add(all)", "self.add(all)", "same = all\nadd(same)", "[all].each { |each| add(each) }", "all << \"s\""].freeze
CASES = [
  *WRITES.flat_map { |write| CHANGES.map { |change| ["#{write}; #{change}".gsub("\n", "; "), whole.("#{write}\n#{change}\nall"), "Q.new.get", "Q#get"] } },
  ["a variable by &&=", "class Q\n  def initialize = @all = [2]\n  def get\n    @all &&= [1]\n    add(@all)\n    @all\n  end\n  def add(all) = all << \"s\"\nend\nQ.new.get\n", "Q.new.get", "Q#get"],
  ["a tuple written twice", "class Q\n  def get\n    all ||= [1, :a]\n    all[1] = 2.5\n    all.last\n  end\nend\nQ.new.get\n", "Q.new.get", "Q#get"],
  ["a hash with a default", "class Q\n  def get\n    all ||= { a: 1 }\n    all.default = \"s\"\n    all[:b]\n  end\nend\nQ.new.get\n", "Q.new.get", "Q#get"],
  ["right: a word", whole.("word ||= \"a\".upcase\nadd(word)\nword"), "Q.new.get", "Q#get"]
].freeze
