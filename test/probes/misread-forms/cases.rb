# frozen_string_literal: true

# Forms that the checkers read in another way than Ruby: a block that takes one
# Array for several parameters with a default, for one beside keywords, or as a
# lambda, and `Hash[pairs]`. The other forms stand beside them as controls.
FORMS = [
  "[[1, \"a\"]].map(&lambda { |a| a }).first",
  "[[1, \"a\"]].map(&(->(a) { a })).first",
  "{ a: 1 }.select { |a, k: 1| @x = a }; @x",
  "{ a: 1 }.each { |a, k: 1| @x = a.size }; @x",
  "Hash.[]([[1, 2]])[1]",
  "::Hash[[[1, 2]]][1]",
  "Hash[*[[[1, 2]]]][1]",
  "Hash.try_convert({ a: 1 })",
  "h = Hash\nh[[[1, 2]]][1]",
  "%w[a].each_with_index.map { |a, k: 1| a }.first",
  "[[1, \"a\"]].map { |a, b = 3| b }.first",
  "[[1, \"a\"]].map { |a, b = 3| a }.first",
  "[[1, \"a\"]].map { |a = 2| a }.first",
  "[[1, \"a\"]].map { |a = 2, b| b }.first",
  "[[1, \"a\"]].map { |a = 2, b = 3| a }.first",
  "[[1, \"a\"]].map { |a = 2, *b| a }.first",
  "[[1, \"a\"]].map { |*a, b| b }.first",
  "[[1, \"a\"]].map { |*a, b| a }.first",
  "[[1, \"a\"]].map { |a, *| a }.first",
  "[[1, \"a\"]].map { |a, (b, c)| b }.first",
  "[[1, \"a\"]].map { |a, k: 1| a }.first",
  "[[1, \"a\"]].map { |a, **k| a }.first",
  "[[1, \"a\"]].map { |a, &b| a }.first",
  "[[1, \"a\"]].map { |a; b| a }.first",
  "[[1, \"a\"]].map { |a, b, c| c }.first",
  "[[1, \"a\"]].map { |a, b, c = 4| c }.first",
  "[[1, \"a\"]].map { |(a, b)| b }.first",
  "[[1, \"a\"]].map { |(a, *b)| b }.first",
  "[[1, \"a\"]].map { |(*a, b)| b }.first",
  "[[1, \"a\"]].map(&->(a) { a }).first",
  "[[1, \"a\"]].map(&->((a, b)) { b }).first",
  "[[1, \"a\"]].map(&proc { |a| a }).first",
  "[[1, \"a\"]].map(&proc { |a, b| b }).first",
  "[[1, \"a\"]].map(&proc { |a, b = 3| b }).first",
  "[[1, \"a\"]].map(&Proc.new { |a, b| b }).first",
  "f = ->(a) { a }\n[[1, \"a\"]].map(&f).first",
  "f = proc { |a, b| b }\n[[1, \"a\"]].map(&f).first",
  "proc { |a, b| b }.call([1, 2])",
  "proc { |a, b = 3| b }.call([1, 2])",
  "proc { |a| a }.call(1, 2)",
  "proc { |a, b| b }.call(1)",
  "lambda { |a, b = 3| b }.call(1)",
  "->(a, b = 3) { b }.call([1, 2])",
  "proc { |a, b| b }.(1, 2, 3)",
  "{ a: 1 }.map { |k, v = 2| v }.first",
  "{ a: 1 }.map(&->(a) { a }).first",
  "{ a: 1 }.each_with_object([]).map { |(k, v), o| v }.first",
  "{ a: 1 }.map { |k, v, w| w }.first",
  "{ a: 1 }.map { |k, v = 2, *w| w }.first",
  "{ a: 1 }.map { |*k| k }.first",
  "{ a: 1 }.select { |*k| @x = k.size }; @x",
  "{ a: 1 }.select { |k, v = \"b\"| @x = v }; @x",
  "{ a: 1 }.select { |k = 1| @x = k.size }; @x",
  "{ a: 1 }.sum { |k, v = 2| v }",
  "Hash[[1].map { |k| [k, k.to_s] }]",
  "Hash[[[1, 2]]]",
  "Hash[{ a: 1 }]",
  "Hash[1, 2]",
  "Hash[*[1, 2]]",
  "Hash[[[1, 2]]][1]",
  "Hash[1, 2][1]",
  "Array({ a: 1 })",
  "Array(nil)",
  "Array([1])",
  "Array(1..2)",
  "Array(1)",
  "Array([[1, 2]]).first",
  "Array(\"a\").first",
  "Rows[[[1, 2]]][1]",
  "[[1, \"a\"]].map { | # one\n(a)| a }.first",
  "[[1, \"a\"]].map { |( # one\na)| a }.first",
  "[[1, \"a\"]].map { |\n# one\n# two\n(a)| a }.first"
].freeze

CASES = FORMS.map do |form|
  [form.lines.map(&:strip).join(form.include?("#") ? " " : "; "), <<~RUBY, "Q.new.get", "Q#get"]
    class Rows < Hash
    end

    class Q
      def get
        #{form}
      end
    end
  RUBY
end.freeze
