# frozen_string_literal: true

# What a list with no name holds after a change, on its way through a
# block, an argument, a pattern, or a write inside another expression to a
# place that has a type. `got` takes nil and a String. In the form of
# bin/probe; PART (0, 1, 2) takes a third.
L = "[1].push(got)"
whole = lambda do |body, before: "", after: ""|
  "#{before}class Q\n  def initialize(got) = @got = got\n  def got = @got\n  def list = [1]\n  def held = @held\n#{body.gsub(/^(?=.)/, "  ")}\nend\nQ.new(nil)\nQ.new(\"a\")\n#{after}"
end
run = "Q.new(\"a\").run"
kept = "q = Q.new(\"a\"); q.run; q.held"
ends = ->(name, value) { [name, whole.("def run\n  #{value}\nend"), run, "Q#run"] }
into = ->(name, value) { [name, whole.("def run\n  #{value}\n  nil\nend"), kept, "Q#held"] }
ALL = [
  ends.("map with a name", "#{L}.map { |one| one }.last"),
  ends.("map with _1", "#{L}.map { _1 }.last"),
  ends.("map with it", "#{L}.map { it }.last"),
  ends.("a return from each", "#{L}.each { |one| return one if one.to_s == \"a\" }\n  1"),
  ends.("a return of it", "#{L}.each { return it if it.to_s == \"a\" }\n  1"),
  ends.("a break", "#{L}.each { |one| break one if one.to_s == \"a\" }"),
  ends.("an added list", "(#{L} + [2])[1]"),
  ends.("a splat", "[*#{L}].last"),
  ends.("a list in a list", "[#{L}].flatten.last"),
  ends.("a hash value", "{ a: #{L} }[:a].last"),
  ends.("a hash splat", "{ **{ a: 1 }.merge!(a: got) }[:a]"),
  ends.("a multiple write", "_, b = #{L}\n  b"),
  ends.("a multiple write with a rest", "_, *b = #{L}\n  b.last"),
  ends.("a pattern", "case #{L}\n  in [_, b] then b\n  end"),
  ends.("a pattern with a rest", "case #{L}\n  in [*, b] then b\n  end"),
  ends.("a hash pattern", "case { a: 1 }.merge!(a: got)\n  in { a: } then a\n  end"),
  ends.("a one-line pattern", "#{L} => [_, b]\n  b"),
  ends.("a for", "b = 1\n  for one in #{L} do b = one end\n  b"),
  ends.("a while", "all = [[1]]\n  while (one = all.shift&.push(got)) do return one.last end\n  1"),
  ends.("a local in a condition", "if (b = #{L}) then b.last else 1 end"),
  ends.("a safe call and an or", "(#{L}&.last || 1)"),
  ends.("an and", "(#{L} && #{L}.last)"),
  ends.("a rescue's value", "(raise \"x\" rescue #{L}.last)"),
  ends.("a begin", "begin\n    #{L}\n  ensure\n    1\n  end.last"),
  ends.("a lambda", "-> { #{L}.last }.call"),
  ends.("a lambda with an argument", "->(all) { all.push(got).last }.call([1])"),
  ends.("a proc over a list", "[[1]].map { |all| all.push(got) }.first.last"),
  ends.("a proc over a list, it", "[[1]].map { it.push(got) }.first.last"),
  ends.("a proc over a list, _1", "[[1]].each { _1.push(got) }.first.last"),
  ends.("an index write", "([1][0] = got)"),
  ends.("an index write in a tap", "[1].tap { |all| all[0] = got }.first"),
  ends.("an index write in a tap, it", "[1].tap { it[0] = got }.first"),
  ends.("an index or write", "({ b: 1 }[:a] ||= got)"),
  ends.("an operator write", "[1].tap { |all| all[0] = all[0].then { got } }.first"),
  ends.("inject", "#{L}.inject { |_, one| one }"),
  ends.("inject into a list", "[1].inject([2]) { |all, _| all << got }.last"),
  ends.("reduce by a name", "[[1], [got]].reduce(:concat).last"),
  ends.("sum of lists", "[[1], [got]].sum([]).last"),
  ends.("a pair", "[1].push(got).each_slice(2).first.last"),
  ends.("zip", "[1].zip(#{L}.reverse).first.last"),
  ends.("group_by", "#{L}.group_by(&:to_s).fetch(\"a\").first"),
  ends.("to_h", "#{L}.to_h { |one| [1, one] }[1]"),
  ends.("a method object", "[1].method(:push).call(got).last"),
  ends.("a freeze and a dup", "#{L}.freeze.dup.last"),
  ends.("itself", "[1].itself.push(got).itself.last"),
  ends.("a string changed", "\"b\".dup.concat(got.to_s).then { |s| [s].push(got).last }"),
  ends.("default of a hash", "Hash.new(1).tap { |h| h.default = got }[:x]"),
  ends.("compare", "#{L}.max_by { |one| one.to_s }"),
  into.("a write in an each", "#{L}.each { |one| @held = one }"),
  into.("a write in an each, it", "#{L}.each { @held = it }"),
  into.("a write in an each, _1", "#{L}.each { @held = _1 }"),
  into.("a write inside a call", "[@held = #{L}.last]"),
  into.("a write in an or", "@held ||= #{L}.last"),
  into.("a write of a list", "@held = #{L}"),
  into.("a write of a list, changed later", "@held = [1]\n  @held.push(got)"),
  into.("a write by several targets", "_, @held = #{L}"),
  into.("a write by a pattern", "case #{L}\n  in [_, b] then @held = b\n  end"),
  into.("a write in a tap", "#{L}.tap { |all| @held = all.last }"),
  ["an argument of a private method", whole.("def run = take(#{L})\nprivate def take(all) = all.last"), run, "Q#run"],
  ["an argument that is an element", whole.("def run = take(#{L}.last)\nprivate def take(one) = one"), run, "Q#run"],
  ["a keyword of a private method", whole.("def run = take(all: #{L})\nprivate def take(all:) = all.last"), run, "Q#run"],
  ["a splat into a private method", whole.("def run = take(*#{L})\nprivate def take(_, two = 1) = two"), run, "Q#run"],
  ["an argument of new", whole.("def run = W.new(#{L}).all.last", before: "class W\n  def initialize(all) = @all = all\n  def all = @all\nend\n"), run, "Q#run"],
  ["an argument of new, the reader", whole.("def run = W.new(#{L}.last)", before: "class W\n  def initialize(one) = @one = one\n  def one = @one\nend\n"), "Q.new(\"a\").run.one", "W#one"],
  ["a yield", whole.("def run = give { |all| all.last }\nprivate def give = yield(#{L})"), run, "Q#run"],
  ["a list from a method", whole.("def run = made.last\nprivate def made = #{L}"), run, "Q#run"],
  ["a method's list, changed twice", whole.("def run = list.push(got).push(2)[1]"), run, "Q#run"],
  ["a super", "class P\n  def run(all) = all.last\nend\n#{whole.("def run(all = nil) = super(#{L})").sub("class Q", "class Q < P")}", run, "Q#run"],
  ["right, map", whole.("def run = [1].map { |one| one + 1 }.last"), run, "Q#run"],
  ["right, a private method", whole.("def run = take([1])\nprivate def take(all) = all.last"), run, "Q#run"],
  ["right, new", whole.("def run = W.new([1]).all.last", before: "class W\n  def initialize(all) = @all = all\n  def all = @all\nend\n"), run, "Q#run"]
]
CASES = (part = ENV["PART"]) ? ALL.select.with_index { |_, at| at % 3 == part.to_i } : ALL
