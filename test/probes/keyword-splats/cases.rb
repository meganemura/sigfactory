# frozen_string_literal: true

# A call that is handed `**options` with values of no known type: the checker
# takes the first overload that such a hash fits. The cases named "sure" keep
# their type, since every overload that the call reaches agrees. In the rest
# the value that comes back is not what the first overload gives.
sig = <<~RBS
  class P
    def tag: (::Integer, ?size: ::Integer) -> ::String | (::Integer, **untyped) -> ::String
    def load: (::Integer, ?size: ::Integer) -> ::Integer | (::Integer, **untyped) -> ::String
    def pack: () -> ::Integer | (::Hash[::Symbol, untyped]) -> ::String
    def keep: [T] (**T) -> T
  end
RBS
lib = <<~RUBY
  class P
    def tag(n, **options) = "a"
    def load(n, **options) = options[:size].is_a?(Integer) ? 1 : "a"
    def pack(options = nil) = options ? "a" : 1
    def keep(**options) = options.values.first
  end
RUBY
below = "class R < P\n  def load(n, **options)\n    super(n, **options)\n  end\n  def tag(n, **options)\n    super(n, **options)\n  end\nend\n"
own = ->(body) { { "probe.rb" => "require_relative 'p_load'\nclass Q\n  def two(**options)\n    #{body}\n  end\nend\n", "p_load.rb" => lib, "sig/p.rbs" => sig } }
# A class below answers `load` with a body of its own, so it has a project of
# its own: beside the other cases it would take their types away.
up = ->(name, target, run) { [name, { "probe.rb" => "require_relative 'p_load'\n#{below}", "p_load.rb" => lib, "sig/p.rbs" => sig }, run, target] }
go = ->(name, body) { [name, own.(body), "Q.new.two(size: 'x')", "Q#two"] }
CASES = [
  go.("sure: every overload gives a string", "P.new.tag(1, **options)"),
  go.("sure: twice", "label = P.new.tag(1, **options)\nlabel + P.new.tag(2, **options)"),
  up.("sure: a super", "R#tag", "R.new.tag(1, size: 'x')"),
  go.("load", "P.new.load(1, **options)"),
  go.("load, a local", "value = P.new.load(1, **options)\nvalue"),
  go.("load, two locals", "value = P.new.load(1, **options)\nother = value\nother"),
  go.("load, a local of a block", "value = nil\n[1].each { value = P.new.load(1, **options) }\nvalue"),
  go.("load, a multiple write", "value, _ = P.new.load(1, **options), 2\nvalue"),
  go.("load, an instance variable", "@value = P.new.load(1, **options)\n@value"),
  go.("load, a memo", "@value ||= P.new.load(1, **options)"),
  go.("load, a branch", "options.empty? ? 1 : P.new.load(1, **options)"),
  go.("load, a return", "return P.new.load(1, **options) if options.any?\n1"),
  go.("load, a list", "[P.new.load(1, **options)].first"),
  go.("load, a changed list", "list = [1]\nlist << P.new.load(1, **options)\nlist.last"),
  go.("load, a hash", "{ a: P.new.load(1, **options) }.fetch(:a)"),
  go.("load, a block", "[1].map { P.new.load(1, **options) }.first"),
  go.("load, tap", "P.new.load(1, **options).tap { |value| value }"),
  go.("load, then", "P.new.load(1, **options).then { |value| value }"),
  go.("load, an operator", "P.new.load(1, **options) * 2"),
  go.("load, a default", "value = P.new.load(1, **options) || 1\nvalue"),
  go.("load, a rescue", "begin\n  P.new.load(1, **options)\nrescue ArgumentError\n  1\nend"),
  go.("load, a changed hash", "more = options.merge(a: 1)\nP.new.load(1, **more)"),
  go.("load, two splats", "P.new.load(1, **{ b: 1 }, **options)"),
  up.("load, a super", "R#load", "R.new.load(1, size: 'x')"),
  go.("a hash or nothing", "P.new.pack(**options)"),
  go.("a type parameter", "P.new.keep(**options)")
].freeze
