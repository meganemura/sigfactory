# A nil put into a collection that no name leads to: the call's value is that
# collection, or comes from it, and its type says nothing of the nil. The
# collection reaches the end of the def through a local, a block, a branch, a
# literal around it, or another method.

HEAD = <<~RUBY
  class Box
    def initialize(got) = @got = got
    def got = @got
RUBY

FORMS = {
  "a local" => ["list = [1].push(got)\nlist", "[1, nil]"],
  "the last" => ["[1].push(got).last", "nil"],
  "in a list" => ["[[1].push(got)]", "[[1, nil]]"],
  "in a hash" => ["{ a: [1].push(got) }", "{ a: [1, nil] }"],
  "a new list" => ["Array.new(2, 1).push(got)", "[1, 1, nil]"],
  "a split text" => ["\"a b\".split.push(got)", "[\"a\", \"b\", nil]"],
  "a sum" => ["([1] + [2]).push(got)", "[1, 2, nil]"],
  "a copy" => ["[1].dup.unshift(got)", "[nil, 1]"],
  "tap" => ["[1].tap { |list| list << got }", "[1, nil]"],
  "tap, a numbered parameter" => ["[1].tap { _1 << got }", "[1, nil]"],
  "then" => ["[1].then { |list| list << got }", "[1, nil]"],
  "an object of a block" => ["[1].each_with_object([2]) { |one, list| list << got }", "[2, nil]"],
  "a branch" => ["(got ? [1] : [2]) << got", "[2, nil]"],
  "a branch at the end" => ["if got then [1] else [2] << got end", "[2, nil]"],
  "an early return" => ["return [1].push(got) if got.nil?\n[2]", "[1, nil]"],
  "a list of a list" => ["[[1]].first << got", "[1, nil]"],
  "each list of a list" => ["[[1]].each { |list| list << got }", "[[1, nil]]"],
  "each list, mapped" => ["[[1]].map { |list| list << got }", "[[1, nil]]"],
  "a list of a hash" => ["{ a: [1] }.fetch(:a) << got", "[1, nil]"],
  "two pushes" => ["[1].push(2).push(got)", "[1, 2, nil]"],
  "a push, then a read" => ["[1].push(got).map { |one| one }", "[1, nil]"],
  "a push, reversed" => ["[1].push(got).reverse", "[nil, 1]"],
  "a sample of one" => ["[].push(1).unshift(got).first", "nil"],
  "a value of a hash" => ["{ a: 1 }.tap { |row| row[:b] = got }", "{ a: 1, b: nil }"],
  "a key of a hash" => ["{ 1 => 1 }.tap { |row| row[got] = 1 }.keys", "[1, nil]"],
  "stored, then read" => ["{ a: 1 }.merge({}).tap { |row| row.store(:b, got) }.values", "[1, nil]"],
  "an instance variable" => ["@list = [1].push(got)\n@list", "[1, nil]"],
  "a list handed on" => ["same([1].push(got))", "[1, nil]"],
  "a list of a method" => ["fresh.push(got)", "[1, nil]"],
  "a safe call" => ["[1]&.push(got)", "[1, nil]"],
  "a begin" => ["begin\n[1].push(got)\nrescue ArgumentError\n[2]\nend", "[1, nil]"],
  "a case" => ["case got\nwhen nil then [1].push(got)\nelse [2]\nend", "[1, nil]"],
  "right, a size" => ["[1].push(got)\n[1].size", "1"]
}.freeze

CASES = FORMS.flat_map do |name, (body, value)|
  rest = "  def same(list) = list\n  def fresh = [1]\nend\nBox.new(nil)\nBox.new(1)\n"
  [
    [name, "#{HEAD}  def made\n#{body.gsub(/^/, "    ")}\n  end\n#{rest}", value, "::Box#made"],
    ["#{name}, through a method", "#{HEAD}  def made = inner\n\n  private def inner\n#{body.gsub(/^/, "    ")}\n  end\n\n  public\n\n#{rest}", value, "::Box#made"]
  ]
end.freeze
