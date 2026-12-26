# frozen_string_literal: true

# An overload that the elements of an argument choose, or what a block gives:
# the checker takes the first one that an untyped part fits. The cases named
# "sure" keep their type, since every overload that fits agrees.
sig = "class P\n  def pick: (::Array[::Integer]) -> ::Integer | (::Array[::String]) -> ::Symbol\n  def kind: (::Array[untyped]) -> ::Integer | (::String) -> ::Symbol\n  def key: (list: ::Array[::Integer]) -> ::Integer | (list: ::Array[::String]) -> ::Symbol\n  def hash: () -> ::Integer\n  def rec: (::Hash[::Symbol, ::Integer]) -> ::Integer | (::Hash[::Symbol, ::String]) -> ::Symbol\n  def blk: () { () -> ::Integer } -> ::Integer | () { () -> ::String } -> ::Symbol\nend\n"
lib = "class P\n  def pick(x) = x.first.is_a?(String) ? :text : 1\n  def kind(x) = x.is_a?(Array) ? 1 : :text\n  def key(list:) = pick(list)\n  def rec(h) = pick(h.values)\n  def blk = yield.is_a?(String) ? :text : 1\nend\n"
own = ->(body) { { "probe.rb" => "require_relative 'p_pick'\nclass Q\n  def two(x)\n    #{body}\n  end\nend\n", "p_pick.rb" => lib, "sig/p.rbs" => sig } }
go = ->(n, b, a = "'a'") { [n, own.(b), "Q.new.two(#{a})", "Q#two"] }
CASES = [
  go.("list", "P.new.pick([x])"), go.("a local", "y = [x]\nr = P.new.pick(y)\nr"), go.("splat list", "P.new.pick([*x])", "['a']"),
  go.("keyword", "P.new.key(list: [x])"), go.("hash braces", "P.new.rec({ a: x })"), go.("hash of a local", "h = { a: x }\nP.new.rec(h)"),
  go.("splat", "P.new.pick(*[[x]])"), go.("keyword splat", "h = { list: [x] }\nP.new.key(**h)"), go.("block", "P.new.blk { x }"),
  go.("to_a", "P.new.pick(x.to_a)", "['a']"), go.("Array()", "P.new.pick(Array(x))"),
  go.("sure: Array of untyped", "P.new.kind([x])"), go.("sure: Array()", "Array([x]).size"), go.("sure: plus", "([1] + [x]).size"),
  go.("sure: zip", "[1].zip([x]).size"), go.("sure: a literal", "P.new.pick([1])"), go.("each_with_object", "[1].each_with_object([]) { |i, a| a << i }.size"),
  go.("sure: merge", "{ a: 1 }.merge({ b: x }).size"),
  go.("sure: two calls of new", "locks = Array.new(2) { Mutex.new }\nlocks.size")
].freeze
