# frozen_string_literal: true

# A list that is set or read by the variable's name, then gets a string, in
# spellings beside those of test/probes/shared-collections/set_by_name_cases.rb.
# `@rows` holds [1] and `last` reads it. In the form of bin/probe.
GETS = {
  "a string" => "instance_variable_get(\"@rows\") << \"a\"",
  "a safe call" => "itself&.instance_variable_get(:@rows) << \"a\"",
  "self" => "self.instance_variable_get(:@rows).push(\"a\")",
  "send" => "send(:instance_variable_get, :@rows) << \"a\"",
  "public_send" => "public_send(:instance_variable_get, :@rows) << \"a\"",
  "a method object" => "method(:instance_variable_get).call(:@rows) << \"a\"",
  "a block of it" => "[:@rows].map(&method(:instance_variable_get)).first << \"a\"",
  "a symbol's proc" => ":instance_variable_get.to_proc.call(self, :@rows) << \"a\"",
  "a name in a local" => "name = :@rows\ninstance_variable_get(name) << \"a\"",
  "a name joined" => "instance_variable_get(\"@\#{\"rows\"}\") << \"a\"",
  "a name in a list" => "%i[@rows].each { |name| instance_variable_get(name) << \"a\" }",
  "each variable" => "instance_variables.each { |name| instance_variable_get(name) << \"a\" }",
  "a local" => "rows = instance_variable_get(:@rows)\nrows << \"a\"",
  "a then" => "instance_variable_get(:@rows).then { |rows| rows << \"a\" }",
  "a target" => "rows, _ = instance_variable_get(:@rows), 1\nrows << \"a\"",
  "another object of the class" => "self.class.zpoke(self)",
  "an object from outside" => "Poker.new.poke(self)",
  "an eval" => "eval(\"@rows\") << \"a\"",
  "a binding" => "binding.eval(\"@rows\") << \"a\"",
  "an instance_eval" => "instance_eval(\"@rows\") << \"a\"",
  "in parentheses" => "(instance_variable_get(:@rows)) << \"a\"",
  "a branch" => "(true ? instance_variable_get(:@rows) : []) << \"a\"",
  "an or" => "(instance_variable_get(:@rows) || []) << \"a\"",
  "an argument" => "zadd(instance_variable_get(:@rows))",
  "concat of the variable" => "[instance_variable_get(:@rows)].each { |rows| rows.concat([\"a\"]) }",
  "a dig" => "{ a: instance_variable_get(:@rows) }[:a] << \"a\"",
  "a keyword" => "zkey(rows: instance_variable_get(:@rows))"
}.freeze
SETS = {
  "set, then the local" => "rows = [1]\ninstance_variable_set(:@rows, rows)\nrows << \"a\"",
  "set, its value" => "rows = instance_variable_set(:@rows, [1])\nrows << \"a\"",
  "set, its value at once" => "instance_variable_set(:@rows, [1]) << \"a\"",
  "set, tap" => "instance_variable_set(:@rows, [1]).tap { |rows| rows << \"a\" }",
  "set, tap before" => "instance_variable_set(:@rows, [1].tap { |rows| @kept = rows })\n@kept << \"a\"",
  "set, then" => "[1].then { |rows| instance_variable_set(:@rows, rows) << \"a\" }",
  "set, a string" => "instance_variable_set(\"@rows\", [1]) << \"a\"",
  "set, sent" => "send(:instance_variable_set, :@rows, [1]) << \"a\"",
  "set, a name in a local" => "name = :@rows\ninstance_variable_set(name, [1]) << \"a\"",
  "set, a method object" => "method(:instance_variable_set).call(:@rows, [1]) << \"a\"",
  "set, a splat" => "instance_variable_set(*[:@rows, [1]]) << \"a\"",
  "set, from another variable" => "@kept = [1]\ninstance_variable_set(:@rows, @kept)\n@kept << \"a\"",
  "set, each" => "{ :@rows => [1] }.each { |name, rows| instance_variable_set(name, rows) << \"a\" }",
  "set, each, a local after" => "all = { :@rows => [1] }\nall.each { |name, rows| instance_variable_set(name, rows) }\nall[:@rows] << \"a\"",
  "set, a value handed in" => "zset([1]) << \"a\"",
  "set, a value of a method" => "instance_variable_set(:@rows, zlist)\nzlist << \"a\"",
  "set, on an object made here" => "Poker.new.lend(self) << \"a\""
}.freeze
TAIL = "  def last = @rows.last\n  def self.zpoke(one) = one.instance_variable_get(:@rows) << \"a\"\n  private\n  def zadd(rows) = rows << \"a\"\n  def zkey(rows:) = rows << \"a\"\n  def zset(rows) = instance_variable_set(:@rows, rows)\n  def zlist = @zlist ||= [1]\n"
POKER = "class Poker\n  def poke(one) = one.instance_variable_get(:@rows) << \"a\"\n  def lend(one) = one.instance_variable_set(:@rows, [1])\nend\n"
made = lambda do |text|
  tail = TAIL.lines.select { |line| line == "  private\n" || line.include?("def last") || %w[zpoke zadd zkey zset zlist].any? { |word| text.include?(word) && line.include?("def #{word}(") || text.include?(word) && line.include?("self.#{word}") || word == "zlist" && text.include?(word) && line.include?("def zlist") } }.join
  "class Q\n  def initialize = @rows = [1]\n  def go\n#{text.gsub(/^/, "    ")}\n  end\n#{tail}end\n#{POKER if text.include?("Poker")}"
end
CASES = GETS.merge(SETS).map { |name, text| [name, made.(text), "q = Q.new; q.go; q.last", "Q#last"] } +
  [["right, read by its name alone", made.("instance_variable_get(:@rows).size"), "q = Q.new; q.go; q.last", "Q#last"], ["right, another variable by its name", made.("instance_variable_set(:@other, 1)"), "q = Q.new; q.go; q.last", "Q#last"]]
