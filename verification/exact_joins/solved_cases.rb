# frozen_string_literal: true

# One type variable of a call that several places solve, one of them
# untyped, and controls with no untyped value in them (their name ends with
# "typed"). x is the untyped value, a Symbol at run time.
#
#   bin/probe verification/exact_joins/solved_cases.rb
BODIES = {
  "Hash of pairs, typed" => ["Hash[[[:a, 1], [:b, 2]]].values.last", nil],
  "block second default, typed" => ["[[1, 2]].map { |i, j = 1| j }.first", nil],
  "block second default, strings" => ["[[\"a\", \"b\"]].map { |i, j = \"c\"| j }.first", nil],
  "block second default, a def's rows" => ["rows.map { |i, j = 1| j }.first", nil],
  "merge of two" => ["{ a: 1 }.merge({ b: 2 }, { c: x }).values.last", nil],
  "merge of two, the other way" => ["{ a: 1 }.merge({ c: x }, { b: 2 }).values[1]", nil],
  "merge of two keys" => ["{ a: 1 }.merge({ \"b\" => 2 }, { x => 1 }).keys.last", nil],
  "union of two" => ["[1].union([2], [x]).last", nil],
  "concat of two" => ["[1].concat([2], [x]).last", nil],
  "zip of two" => ["[1].zip([2], [x]).first.last", nil],
  "product of two" => ["[1].product([2], [x]).first.last", nil],
  "push of two" => ["[1].push(2, x).last", nil],
  "values of two" => ["[1].chain([2], [x]).to_a.last", nil],
  "set union" => ["(Set.new([1]) | [x]).to_a.last", nil],
  "set union by name" => ["Set.new([1]).union([x]).to_a.last", nil],
  "set plus" => ["(Set.new([1]) + [x]).to_a.last", nil],
  "set union of a set" => ["(Set.new([1]) | Set.new([x])).to_a.last", nil],
  "set union of untyped" => ["(Set.new([1]) | xs).to_a.last", nil],
  "set union of a def's rows" => ["(Set.new([1]) | [any]).to_a.last", nil],
  "set xor" => ["(Set.new([1]) ^ [x]).to_a.include?(:sym) ? (Set.new([1]) ^ [x]).to_a.find { |i| i != 1 } : x", nil],
  "set merge" => ["Set.new([1]).merge([x]).to_a.last", nil],
  "set minus" => ["(Set.new([1]) - [x]).to_a.last", nil],
  "produce" => ["Enumerator.produce(1) { |i| x }.first(2).last", nil],
  "produce, next" => ["e = Enumerator.produce(1) { x }\ne.next\ne.next", nil],
  "produce, take" => ["Enumerator.produce(1) { |i| x }.take(2).last", nil],
  "produce, lazy" => ["Enumerator.produce(1) { |i| x }.lazy.map { |i| i }.first(2).last", nil],
  "own two" => ["both(1, x)", "  def both: [A] (A, A) -> A"],
  "own two, the other way" => ["both(x, 1)", "  def both: [A] (A, A) -> A"],
  "own list" => ["list(1, x).last", "  def list: [A] (*A) -> Array[A]"],
  "own block" => ["given(1) { x }", "  def given: [A] (A) { (A) -> A } -> A"],
  "own block first" => ["given(1) { |i| i > 5 ? i : x }", "  def given: [A] (A) { (A) -> A } -> A"],
  "own hash" => ["named(a: 1, b: x)", "  def named: [A] (a: A, b: A) -> A"],
  "own interface" => ["from(1, [x])", "  def from: [A] (A, _Each[A]) -> A"],
  "own array" => ["also([1], [x]).last", "  def also: [A] (Array[A], Array[A]) -> Array[A]"],
  "own bound" => ["high(1, x)", "  def high: [A < Object] (A, A) -> A"],
  "own proc" => ["done(1, -> { x })", "  def done: [A] (A, ^() -> A) -> A"],
  "own yield twice" => ["given(1) { next x if c == false; 1 }", "  def given: [A] (A) { (A) -> A } -> A"],
  "Array.new of a list" => ["Array.new([1, x]).last", nil],
  "Array.new with a block" => ["Array.new(1) { x }.last", nil],
  "inject by name" => ["[1, x].inject { |a, b| b }", nil],
  "inject of a pair" => ["[1].inject([1]) { |a, b| a + [x] }.last", nil],
  "each_with_index" => ["[x].each_with_index.map { |i, at| i }.first", nil],
  "with_index" => ["[1].map.with_index { |i, at| x }.first", nil],
  "each_with_object hash" => ["[1].each_with_object({ a: 1 }) { |i, all| all[:b] = x }.values.last", nil],
  "chunk_while" => ["[1, x].chunk_while { false }.to_a.last.last", nil],
  "slice_when" => ["[1, x].slice_when { true }.to_a.last.last", nil],
  "tally" => ["[1, x].tally.keys.last", nil],
  "zip with a block" => ["last = 1\n[1].zip([x]) { |a, b| last = b }\nlast", nil],
  "fetch_values" => ["{ a: 1 }.fetch_values(:b) { x }.last", nil],
  "values_at of a hash" => ["{ a: 1, b: x }.values_at(:b).last", nil],
  "hash any" => ["{ a: 1, b: x }.max_by { |k, v| v.to_s }.last", nil],
  "hash find" => ["{ a: 1, b: x }.find { |k, v| v == x }.last", nil],
  "hash to_a" => ["{ a: 1, b: x }.to_a.last.last", nil],
  "hash sort_by" => ["{ a: 1, b: x }.sort_by { |k, v| k }.last.last", nil],
  "hash min_by" => ["{ a: 1, b: x }.invert.keys.last", nil],
  "hash filter_map" => ["{ a: 1, b: x }.filter_map { |k, v| v if k == :b }.first", nil],
  "hash reduce" => ["{ a: 1, b: x }.reduce(1) { |a, (k, v)| v }", nil],
  "hash dig" => ["{ a: { b: 1 }, c: { b: x } }.dig(:c, :b)", nil],
  "hash default" => ["h = { a: 1 }\nh.default = x\nh[:z]", nil],
  "hash compute" => ["h = Hash.new { |all, k| x }\nh[:a] = 1\nh[:z]", nil],
  "Data" => ["Data.define(:a).new(a: x).a", nil],
  "Comparable clamp" => ["1.clamp(x_low, 5)", nil],
  "Integer coerce" => ["1 + number", nil],
  "Integer pow" => ["2 ** number", nil],
  "Integer times" => ["2 * number", nil],
  "Array times" => ["([1] * 2).last && x", nil],
  "sum of floats" => ["[1, number].sum", nil],
  "max of two" => ["[1, number].max", nil],
  "minmax" => ["[1, number].minmax.last", nil],
  "max of numbers" => ["[1].max_by { 1 } && [1, number].max(1).first", nil],
  "sort" => ["[1, number].sort.last", nil],
  "bsearch" => ["[1, x].bsearch { |i| i == x }", nil],
  "sample" => ["[x].sample", nil],
  "shift" => ["[x, 1].shift", nil],
  "delete" => ["[1].delete(5) { x }", nil],
  "delete of a hash" => ["{ a: 1 }.delete(:b) { x }", nil],
  "pack" => ["[1, x].last.then { |i| i }", nil],
}.freeze

CASES = BODIES.map do |name, (body, sig)|
  source = <<~RUBY
    class Q
      def go(c = false, x = :sym, xs = [:sym], number = 2.5, x_low = 1.5)
    #{body.gsub(/^/, "    ")}
      end
      def any = [:sym].sample
      def rows = [[1, 2]]
      def both(a, b) = [a, b].find { |i| i != 1 }
      def list(*all) = all
      def given(a) = yield(a)
      def named(a:, b:) = b
      def from(a, b) = b.first
      def also(a, b) = a + b
      def high(a, b) = both(a, b)
      def done(a, b) = b.call
    end
  RUBY
  source = { "lib/q.rb" => source, "sig/q.rbs" => "class Q\n#{sig}\nend\n" } if sig
  [name, source, "Q.new.go", "Q#go"]
end.freeze
