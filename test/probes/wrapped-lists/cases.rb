# frozen_string_literal: true

# `Array(value)` of an untyped value: Ruby hands on the value itself where that
# is a list, of any class, and asks any other for its `to_ary` and its `to_a`.
# So no type stands on such a list here, whatever the value turns out to be.
sig = "class P\n  def pick: (::Array[::Integer]) -> ::Integer | (::Array[::String]) -> ::Symbol\n  def kind: (::Array[untyped]) -> ::Integer | (::String) -> ::Symbol\n  def one: ((::Integer | ::String)) -> ::Symbol | (::Array[::Integer]) -> ::Array[::Integer]\nend\n"
lib = "class P\n  def pick(x) = x.first.is_a?(String) ? :text : 1\n  def kind(x) = x.is_a?(Array) ? 1 : :text\n  def one(x) = x.is_a?(Array) ? [1] : :text\nend\n"
go = lambda do |name, body, given = "'a'", more = ""|
  [name, { "probe.rb" => "require_relative 'p'\n#{more}class Q\n  def two(x)\n    #{body}\n  end\nend\n", "p.rb" => lib, "sig/p.rbs" => sig }, "Q.new.two(#{given})", "Q#two"]
end
CASES = [
  go.("the list", "Array(x)"), go.("the list of nil", "Array(x)", "nil"), go.("the list of a hash", "Array(x)", "{ a: 1 }"),
  go.("a choice by the elements", "P.new.pick(Array(x))"),
  go.("a choice by the elements of nil", "P.new.pick(Array(x))", "nil"),
  go.("sure: one that takes a list", "P.new.kind(Array(x))"), go.("sure: another", "P.new.one(Array(x))"),
  go.("sure: each element made anew", "Array(x).map { |each| each.to_s.size }"),
  go.("sure: made by a class", "Array(x).map { |each| P.new }"),
  go.("sure: of two values", "Array(x[:a] || x[:b]).map { |each| P.new }", "{ b: 1 }"),
  go.("an element", "Array(x).first"), go.("an element or one", "Array(x).first || 1"), go.("nil or one", "Array(x).first || 1", "nil"),
  go.("the largest", "Array(x).max"), go.("a fold", "Array(x).inject { |a, b| 1 }"), go.("a fold of two", "Array(x).inject { |a, b| 1 }", "[:a, :b]"),
  go.("apart", "a, b = Array(x)\nb"), go.("apart, the rest", "a, *b = Array(x)\nb", "[1, :b]"),
  go.("taken on", "[*Array(x), 1]"), go.("added to", "list = Array(x)\nlist << 1\nlist"), go.("added to, read", "list = Array(x)\nlist << 1\nlist.first"),
  go.("a splat", "Array(*x)", "[[:a]]"), go.("two on a line", "[Array(x).first, Array(2).first]"),
  go.("a block that says next", "Array(x).map { |each| next :none if each; 1 }"),
  go.("filter_map", "Array(x).filter_map { |each| P.new if each }"),
  go.("a def of its own", "Array(x).map { |each| 1 }", "'a'", "class Q\n  def Array(x) = Odd.new\nend\nclass Odd\n  def map = :odd\nend\n"),
  go.("a def on every object", "Array(x).map { |each| 1 }", "'a'", "module Kernel\n  def Array(x) = Odd.new\nend\nclass Odd\n  def map = :odd\nend\n"),
  go.("a computed def", "Array(x).map { |each| 1 }", "'a'", "class Q\n  define_method(%w[Ar ray].join) { |x| Odd.new }\nend\nclass Odd\n  def map = :odd\nend\n"),
  go.("a list of its own kind", "Array(x).map { |each| 1 }", "Odd.new", "class Odd < ::Array\n  def map = :odd\nend\n"),
  go.("a to_a of its own", "Array(x).first", "Odd.new", "class Odd\n  def to_a = [:odd]\nend\n"),
  go.("extended", "Array(x).size", "[1].extend(Odd)", "module Odd\n  def size = :b\nend\n"),
  *{
    "to_ary first" => "def to_a = [1]\n  def to_ary = [:b]", "to_ary alone" => "def to_ary = [:b]", "to_a nil" => "def to_a = nil", "a private to_a" => "private def to_a = [:b]",
    "a missing to_a" => "def method_missing(n, *) = n == :to_a ? [1] : super\n  def respond_to_missing?(n, all = false) = n == :to_a", "a to_a of one object" => "def initialize = define_singleton_method(:to_a) { [:b] }"
  }.map do |name, body|
    [name, { "probe.rb" => "class Box\n  #{body}\nend\nclass Q\n  def box(x) = Array(x).map { |_| Box.new }.first\n  def two(x) = Array(box(x)).first\nend\n" }, "Q.new.two(['a'])", "Q#two"]
  end
].freeze
