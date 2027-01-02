# frozen_string_literal: true

# A keyword whose name the text computes, as `put(key => 1)`: it may be any
# of the method's, so it is no call without one.
sig = <<~RBS
  class P
    def load: (?size: ::Integer) -> ::Integer | (?size: ::String) -> ::String
    def either: [T] (T, ?size: T) -> T
    def tag: (?size: ::Integer) -> ::String | (**untyped) -> ::String
  end
RBS
lib = "class P\n  def load(size: 1) = size\n  def either(n, size: nil) = size || n\n  def tag(**) = \"a\"\nend\n"
go = ->(name, body, run = "Q.new.two(:size)", target = "Q#two", more: "") { [name, { "probe.rb" => "require_relative 'p_load'\nclass Q\n#{more}  def two(key)\n    #{body}\n  end\nend\n", "p_load.rb" => lib, "sig/p.rbs" => sig }, run, target] }
own = "  def one = put(size: 1)\n  private def put(size: 1) = size\n"
CASES = [
  go.("a parameter", "put(key => 's')", more: own),
  go.("a parameter, by the name of the method", "put(key => 's')", "Q.new.two(:size)", "Q#put", more: own),
  go.("a parameter, a key with a part", "put(\"si\#{'ze'}\": 's')", more: own),
  go.("a parameter, beside a name", "pair(other: 1, key => 's')", more: "  def one = pair(size: 1, other: 2)\n  private def pair(other:, size: 1) = size\n"),
  go.("sure: a parameter, the key written", "put(size: 2)", more: own),
  go.("sure: a parameter, the key in quotes", "put(\"size\": 2)", more: own),
  go.("an overload", "P.new.load(key => 's')"), go.("an overload, a local", "one = P.new.load(key => 's')\n    one"),
  go.("a type parameter", "P.new.either(1, key => 's')"),
  go.("sure: every overload gives a string", "P.new.tag(key => 's')")
].freeze
