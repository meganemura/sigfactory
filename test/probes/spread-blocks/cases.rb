# frozen_string_literal: true

# A block or a multiple assignment that takes a value apart. Of a value that
# is an Array on some ways and something else on others, both checkers give
# the first parameter the whole and the rest nil; Ruby takes the Array apart.
# And the value of `a, b = value` is the value, not the Array made of it.
# Each form is the end of a def, or its text with `@x` read after it.
# [name, files, run-time expression]
SHAPES = <<~'RUBY'
  class Q
    def list = "1 2".split.map(&:to_i)
    def words = "a b".split
    def some(flag = true) = flag ? list : nil
    def text(flag = true) = flag ? words : "x"
    def pair(flag = true) = flag ? [1, "a"] : nil
    def get
RUBY
FORMS = [
  # One value for several parameters.
  "[some].map { |a, b| b }", "[some].map { |a, *b| b }", "[some].map { |a, b = 5| b }", "[some].map { |a,| a }", "[some].map { |*a, b| b }", "[some].map { _2 }", "[some].map { [_1, _2] }",
  "[text].flat_map { |a, b| b }", "[pair].map { |a, b| b }", "[some, 5].select { |a, b| b }", "[some].each { |a, b| @x = b }\n@x", "[some].each { |a, b| return b }\n5", "[some].find { |a, b| @x = b }\n@x",
  "[some].filter_map { |a, b| b }", "[some].sort_by { |a, b| @x = b.to_i }\n@x", "[some].group_by { |a, b| b }", "[some].partition { |a, b| @x = b }\n@x", "[some].to_h { |a, b| [1, b] }", "[some].sum { |a, b| b.to_i }",
  "[some].any? { |a, b| @x = b }\n@x", "[some].count { |a, b| @x = b }\n@x", "[some].each_entry { |a, b| @x = b }\n@x", "[some].reverse_each { |a, b| @x = b }\n@x", "[some].cycle { |a, b| return b }",
  "[some].lazy.map { |a, b| b }.to_a", "[some].each.map { |a, b| b }", "[some].to_set.map { |a, b| b }", "[some].min_by { |a, b| @x = b }\n@x", "[some].uniq { |a, b| @x = b }\n@x", "[some].take_while { |a, b| @x = b }\n@x",
  "some.then { |a, b| a }", "some.then { |(a, b)| b }", "some.tap { |(a, b)| @x = b }\n@x", "[some, some].each_slice(2).map { |a, (b, c)| c }", "[some].each_slice(1) { |(a, b)| @x = a }\n@x", "[some].each_slice(1) { |((a, b))| @x = b }\n@x",
  # A value in a value.
  "[[1, list]].map { |a, (b, c)| c }", "[[some, 1]].map { |(a, b), c| b }", "[[[some]]].map { |((a, b))| b }", "[[1, [2, some]]].map { |a, (b, (c, d))| d }", "{ x: some }.map { |a, (b, c)| c }", "{ x: some }.each { |a, (b, c)| @x = c }\n@x",
  "{ some => 1 }.map { |(a, b), c| b }", "{ x: [1, \"a\"] }.map { |a, (b, c)| c }",
  # Two values for the block.
  "[some].each_with_index.map { |(a, b), i| b }", "[some].each_with_index { |(a, b), i| @x = b }\n@x", "[some].map.with_index { |(a, b), i| b }", "[some].each_with_object([]) { |(a, b), all| @x = b }\n@x", "[some].inject(0) { |sum, (a, b)| b }",
  "[some, some].inject { |sum, (a, b)| @x = b; sum }\n@x", "[some, some].sort { |(a, b), (c, d)| @x = d; 0 }\n@x", "[some, some].max { |a, (b, c)| @x = c; 0 }\n@x", "[1].zip([some]) { |a, (b, c)| @x = c }\n@x", "[1].zip([some]).map { |a, (b, c)| c }",
  "[1].each_with_object(some(false) || some) { |a, (b, c)| @x = c }\n@x", "[1].inject(some) { |(a, b), c| @x = b; list }\n@x", "[some].product([1]).map { |(a, b), c| b }", "words.zip([some]).to_h { |a, (b, c)| [a, c] }",
  # Values that the name of the call alone tells of.
  "\"ab\".scan(/(a)(b)/) { |a, b| @x = b }\n@x", "\"ab\".scan(/(a)(b)/).each { |a, b| @x = b }\n@x", "\"ab\".scan(/(a)(b)/).to_h { |a, b| [a, b] }", "for a, b in [some] do @x = b end\n@x", "for a, (b, c) in [[1, some]] do @x = c end\n@x",
  "[[1, some]].each { |a, (b, c)| return c }\n5", "[some].chunk_while { |(a, b), c| @x = b }.to_a\n@x", "[some].fetch(5) { |a, b| b }", "[some].dig(0).then { |(a, b)| b }", "[some].each_cons(1).map { |((a, b))| b }",
  # The value of a multiple assignment.
  "(a, b = some(false))", "a, b = some(false)", "c = (a, b = some(false))\nc", "@x = (a, b = some(false))\n@x", "(a, b = text(false))", "[1].map { a, b = some(false) }", "[1].map { a, b = text(false) }.first", "some(true) ? (a, b = text(false)) : 1",
  "if some then a, b = text(false) end", "begin; a, b = text(false); end", "(a, *b = text(false))", "((a, b), c = text(false))", "[(a, b = text(false))]", "p1 = [1].then { a, b = some(false) }\np1", "(@a, @b = text(false))",
  "case 1 when 1 then a, b = text(false) end", "return (a, b = some(false))", "a, b = text(false) rescue 1", "x = y = (a, b = text(false))\nx",
  # Read right: one Array, one tuple, or an Array written there.
  "[[1, \"a\"]].map { |a, b| b }", "[list].map { |a, b| b }", "[list].each_with_index.map { |(a, b), i| b }", "a, b = 1, 2", "a, b = list\na", "[1].each { a, b = some(false) }\n1", "list.map { |a, b| a }", "words.each_with_index.map { |a, i| i }"
].freeze
OWN = <<~'RUBY'
  class Listed
    def to_ary = [1, "b"]
  end
RUBY
GIVER = <<~'RUBY'
  class Giver
    def each_part = yield([1, "b"])
    def each_two = yield(1, [2, "c"])
  end
RUBY
GIVES = "class Giver\n  def each_part: () { ((Array[Integer | String])?) -> void } -> void\n  def each_two: () { (Integer, [Integer, String]) -> void } -> void\nend\n"
CASES = [
  *FORMS.each_with_index.map { |form, i| ["SB#{i} #{form.inspect}", { "probe.rb" => "#{SHAPES}#{form.gsub(/^/, "    ")}\n  end\nend\n" }, "Q.new.get"] },
  ["SB own to_ary", { "probe.rb" => "#{OWN}#{SHAPES}    [Listed.new].map { |a, b| b }.first\n  end\nend\n" }, "Q.new.get"],
  ["SB a signature's block", { "sig/giver.rbs" => GIVES, "probe.rb" => "#{GIVER}#{SHAPES}    Giver.new.each_part { |a, b| @x = b }\n    @x\n  end\nend\n" }, "Q.new.get"],
  ["SB a signature's block of two", { "sig/giver.rbs" => GIVES, "probe.rb" => "#{GIVER}#{SHAPES}    Giver.new.each_two { |a, (b, c)| @x = c }\n    @x\n  end\nend\n" }, "Q.new.get"]
].freeze
