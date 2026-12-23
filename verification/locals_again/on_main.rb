# frozen_string_literal: true

# Forms next to the rule on locals that are written again, which it does not
# touch: the parameters of a block that take a value apart, the value of a
# multiple assignment, and a set that merges what nobody typed.
#
#   bin/probe --checker scarp verification/locals_again/on_main.rb
row = lambda do |name, body, more = ""|
  text = "class Q\n  def numbers = \"1 2\".split.map(&:to_i)\n  def words = \"a b\".split\n  def pairs = { a: 1, b: 2 }\n  def some(flag) = flag ? numbers : nil\n  def any(value) = value\n  def get\n#{body.gsub(/^(?=.)/, "    ")}\n  end\n#{more}end\n"
  [name, { "probe.rb" => text }, "Q.new.get"]
end
CASES = [
  row.("control: a list of pairs", "[[1, \"a\"]].map { |a, b| b }"),
  row.("control: a hash", "pairs.map { |k, v| v }"),
  row.("control: a hash with an index", "pairs.each_with_index.map { |(k, v), i| v }"),
  row.("control: a hash with an object", "pairs.each_with_object([]) { |(k, v), all| return v }\n5"),
  row.("control: a list of lists", "[numbers].map { |a, b| b }"),
  row.("a list or nil", "[some(true)].map { |a, b| b }"),
  row.("a list or nil, the rest", "[some(true)].map { |a, *b| b }"),
  row.("a list or nil, each", "[some(true)].each { |a, b| return b }\n5"),
  row.("a list or nil, a tuple", "[nil, [1, \"a\"]].each { |a, b| return b if a }\n5"),
  row.("a slice or nil", "[numbers.each_slice(2).first].map { |a, b| b }"),
  row.("a list or a number", "[numbers, 5].map { |a, b| b }"),
  row.("a list in a list with a number", "[[1, numbers]].map { |a, (b, c)| c }"),
  row.("a pair in a list with a text", "[[\"x\", [1, 2]], [\"y\", [3, 4]]].map { |a, (b, c)| c }"),
  row.("a pair in a value of a hash", "{ x: [1, 2] }.map { |a, (b, c)| c }"),
  row.("a list in a value of a hash", "{ x: numbers }.map { |a, (b, c)| c }"),
  row.("a list or nil in a value of a hash", "{ x: some(true) }.map { |a, (b, c)| c }"),
  row.("a pair with an index", "[numbers].each_with_index.map { |(a, b), i| b }"),
  row.("a list or nil with an index", "[some(true)].each_with_index.map { |(a, b), i| b }"),
  row.("a list or nil with an object", "[some(true)].each_with_object([]) { |(a, b), all| return b }\n5"),
  row.("a list or nil, reduce", "[some(true)].reduce(0) { |sum, (a, b)| return b }"),
  row.("a list or nil, then", "some(true).then { |(a, b)| b }"),
  row.("a list or nil, tap", "some(true).tap { |(a, b)| return b }\n5"),
  row.("a list or nil, a lambda", "->((a, b)) { b }.call(some(true))"),
  row.("a match, scan", "\"ab\".scan(/(a)(b)/).map { |a, b| b }"),
  row.("a list or nil, yielded", "give { |a, b| return b }\n5", "  def give = yield(some(true))\n"),
  row.("the value of a multiple assignment", "(a, b = some(false))"),
  row.("the value of it, in a local", "c = (a, b = some(false))\nc"),
  row.("the value of it, asked", "c = (a, b = some(false)) ? 5 : \"none\"\nc"),
  row.("the value of it, in a case", "case (a, b = some(false))\nwhen nil then \"none\"\nelse 5\nend"),
  row.("a set, merge", "set = numbers.to_set\nset.merge(any(words))\nset.to_a"),
  row.("a set, merge in place of the value", "numbers.to_set.merge(any(words)).to_a"),
  row.("a set, add", "set = numbers.to_set\nset.add(any(\"a\"))\nset.to_a"),
  row.("a set, add?", "set = numbers.to_set\nset.add?(any(\"a\"))\nset.to_a"),
  row.("a set, replace", "set = numbers.to_set\nset.replace(any(words))\nset.to_a"),
  row.("a set, map!", "set = numbers.to_set\nset.map! { any(\"a\") }\nset.to_a"),
  row.("a set, flatten!", "set = numbers.to_set\nset.merge([any(Set[\"a\"])])\nset.flatten!\nset.to_a"),
  row.("a set, merge of a list", "set = numbers.to_set\nset.merge([any(\"a\")])\nset.to_a")
].freeze
