# frozen_string_literal: true

# More calls that are handed `**options` with values of no known type, for bin/probe.
# The value comes from another overload than the first. "sure" marks a control that keeps its type.
SIG = <<~RBS
  class P
    def tag: (::Integer, ?size: ::Integer) -> ::String | (::Integer, **untyped) -> ::String
    def load: (::Integer, ?size: ::Integer) -> ::Integer | (::Integer, **untyped) -> ::String
    def []: (::Integer, ?size: ::Integer) -> ::Integer | (::Integer, **untyped) -> ::String
    def call: (::Integer, ?size: ::Integer) -> ::Integer | (::Integer, **untyped) -> ::String
    def run: (?size: ::Integer) { (::Integer) -> untyped } -> ::Integer | (**untyped) { (::Integer) -> untyped } -> ::String
    def many: (*::Integer, ?size: ::Integer) -> ::Integer | (*untyped, **untyped) -> ::String
    def either: [T] (T, ?size: T) -> T
    def fallback: [T] (?size: T) -> (T | ::Integer)
    def listed: [T] (**T) -> ::Array[T]
    def yields: [T] (?size: T) { (T) -> T } -> T
    def me: (?size: ::Integer) -> self | (**untyped) -> ::String
    def maybe: (?size: ::Integer) -> ::Integer | (**untyped) -> ::Integer?
    def same: (?size: ::Integer) -> ::Array[::Integer] | (**untyped) -> ::Array[::String]
    def needs: (size: ::Integer) -> ::Integer | (size: untyped) -> ::String | () -> ::Symbol
    def self.make: (?size: ::Integer) -> ::Integer | (**untyped) -> ::String
    def value=: (untyped) -> untyped
    def value: () -> untyped
  end
RBS
LIB = <<~RUBY
  class P
    def pick(options) = options[:size].is_a?(Integer) || options.empty? ? 1 : "a"
    def tag(n, **options) = "a"
    def load(n, **options) = pick(options)
    def [](n, **options) = pick(options)
    def call(n, **options) = pick(options)
    def run(**options) = (yield(1); pick(options))
    def many(*list, **options) = pick(options)
    def either(first, size: nil) = size || first
    def fallback(size: 1) = size
    def listed(**options) = options.values
    def yields(size: nil) = yield(size)
    def me(**options) = pick(options) == 1 ? self : "a"
    def maybe(**options) = pick(options) == 1 ? 1 : nil
    def same(**options) = [pick(options)]
    def needs(size: :none) = size == :none ? :none : pick({ size: size })
    def self.make(**options) = new.pick(options)
    attr_accessor :value
  end
RUBY
form = ->(name, body, args: "size: 'x'", params: "**options", more: "") {
  [name, { "probe.rb" => "require_relative 'p_load'\n#{more}class Q\n  def two(#{params})\n    #{body.gsub("\n", "\n    ")}\n  end\nend\n", "p_load.rb" => LIB, "sig/p.rbs" => SIG }, "Q.new.two(#{args})", "Q#two"]
}
CASES = [
  form.("sure", "P.new.tag(1, **options)"),
  form.("sure, a block beside", "[1].each { |n| P.new.load(n, **options) }\nP.new.tag(1, **options)"),
  form.("load", "P.new.load(1, **options)"),
  form.("safe navigation", "P.new&.load(1, **options)"),
  form.("numbered block", "[1].map { P.new.load(_1, **options) }.first"),
  form.("it block", "[1].map { P.new.load(it, **options) }.first"),
  form.("call with a block", "P.new.run(**options) { |n| n }"),
  form.("call with a numbered block", "P.new.run(**options) { _1 }"),
  form.("call with an it block", "P.new.run(**options) { it }"),
  form.("call with a block argument", "P.new.run(**options, &:itself)"),
  form.("index", "P.new[1, **options]"),
  form.("short call", "P.new.(1, **options)"),
  form.("singleton", "P.make(**options)"),
  form.("positional splat beside", "P.new.many(*[1], **options)"),
  form.("positional splat of nothing known", "P.new.many(*list, **options)", params: "list, **options", args: "[1], size: 'x'"),
  form.("anonymous", "P.new.load(1, **)", params: "**"),
  form.("everything", "P.new.load(...)", params: "...", args: "1, size: 'x'"),
  form.("a positional hash", "P.new.load(1, **options)", params: "options", args: "{ size: 'x' }"),
  form.("a hash made here", "P.new.load(1, **{ size: value })", params: "value", args: "'x'"),
  form.("a local hash", "options = { size: value }\nP.new.load(1, **options)", params: "value", args: "'x'"),
  form.("a keyword alone", "P.new.load(1, size: value)", params: "value", args: "'x'"),
  form.("a keyword before", "P.new.load(1, size: 1, **options)"),
  form.("a keyword after", "P.new.load(1, **options, size: 1)", args: "wide: 'x'"),
  form.("slice", "P.new.load(1, **options.slice(:size))"),
  form.("compact", "P.new.load(1, **options.compact)"),
  form.("to_h", "P.new.load(1, **options.to_h { |k, v| [k, v] })"),
  form.("transform", "P.new.load(1, **options.transform_values(&:to_s))"),
  form.("nil or hash", "P.new.load(1, **(options || {}))", params: "options = nil", args: "{ size: 'x' }"),
  form.("choice", "P.new.load(1, **(options.any? ? options : {}))"),
  form.("string keys", "P.new.load(1, **options)", params: "options", args: "{ 'size' => 1 }"),
  form.("a type parameter, either", "P.new.either(1, **options)"),
  form.("a type parameter, fallback", "P.new.fallback(**options)"),
  form.("a type parameter, listed", "P.new.listed(**options).first"),
  form.("a type parameter, yields", "P.new.yields(**options) { |v| v }"),
  form.("self or a string", "P.new.me(**options)"),
  form.("nil in one", "P.new.maybe(**options)"),
  form.("lists that differ", "P.new.same(**options)"),
  form.("lists that differ, first", "P.new.same(**options).first"),
  form.("a needed keyword", "P.new.needs(**options)"),
  form.("a needed keyword, nothing", "P.new.needs(**options)", args: ""),
  form.("chain of one name", "P.new.me(**options).me", args: ""),
  form.("same place, one name twice", "P.new.me.me(**options)"),
  form.("interpolated", "\"\#{P.new.load(1, **options)}\"\nP.new.load(1, **options)"),
  form.("written", "p = P.new\np.value = P.new.load(1, **options)\np.value"),
  form.("operator write", "sum = 0\nsum += P.new.load(1, **options)\nsum", args: "size: 'x'"),
  form.("or write", "sum = nil\nsum ||= P.new.load(1, **options)\nsum"),
  form.("ends a case", "case options\nin { size: Integer } then 1\nelse P.new.load(1, **options)\nend"),
  form.("lambda", "->(**more) { P.new.load(1, **more) }.call(**options)"),
  form.("private helper", "help(**options)\n  end\n  private def help(**more)\n    P.new.load(1, **more)"),
  form.("send", "P.new.public_send(:load, 1, **options)"),
  form.("method object", "P.new.method(:load).call(1, **options)"),
  form.("tab before", "\tP.new.load(1, **options)"),
  form.("wide characters before", "\"\u3042\u3044\"; P.new.load(1, **options)"),
  form.("wide characters, sure name", "\"\u3042\u3044\u3046\"; x = P.new.tag(1, **options); P.new.load(1, **options)"),
  form.("two lines", "P.new\n  .load(\n    1,\n    **options\n  )"),
  form.("Ruby's p", "p(**options)"),
  form.("Ruby's index", "[1, 2].index(**options)"),
  form.("Ruby's push", "[1].push(**options).last"),
  form.("Ruby's push, an ivar", "@list = [1]\n@list.push(**options)\n@list.last"),
  form.("Ruby's first", "[1].first(**options)", args: ""),
  form.("Ruby's Array", "Array(**options)"),
  form.("Ruby's Integer", "Integer(\"z\", **options)", args: "exception: false"),
  form.("Ruby's Float", "Float(\"z\", **options)", args: "exception: false"),
  form.("Ruby's clone", "\"a\".clone(**options)", args: "freeze: true"),
  form.("Ruby's step", "1.step(**options)", args: "by: 2, to: 5"),
  form.("Ruby's step float", "1.step(**options).first", args: "by: 0.5, to: 5"),
  form.("Ruby's lines", "\"a\\nb\".lines(**options)", args: "chomp: true"),
  form.("Ruby's merge", "{ a: 1 }.merge(**options)[:size]"),
  form.("Ruby's store", "h = { a: 1 }\nh.update(**options)\nh.values.last"),
  form.("Ruby's Hash", "Hash(**options)"),
  form.("Ruby's Struct", "Struct.new(:size, keyword_init: true).new(**options).size"),
  form.("Ruby's rand", "[1, 'b'].sample(**options)", args: "random: Random.new(1)"),
  form.("Ruby's sum", "[1].sum(**options)", args: ""),
  form.("Ruby's max", "[3, 1].max(**options)", args: ""),
  form.("Ruby's round", "2.5.round(**options)", args: "half: :even"),
  form.("Ruby's then", "1.then { |n| P.new.load(n, **options) }")
].freeze
