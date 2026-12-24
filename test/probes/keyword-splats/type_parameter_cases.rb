# frozen_string_literal: true

# A type parameter that a keyword of the splat may fill as well as a plain argument.
SIG = <<~RBS
  class P
    def either: [T] (T, ?size: T) -> T
    def rest: [T] (T, **T) -> T
    def needs: [T] (T, size: T) -> T
    def optional: [T] (T, ?size: T?) -> T
    def listed: [T] (T, ?size: T) -> ::Array[T]
    def inside: [T] (T, ?size: ::Array[T]) -> T
    def bounded: [T < ::Object] (T, ?size: T) -> T
    def block: [T] (?size: T) { () -> T } -> T
    def two: [T] (T, ?size: T) -> T | [T] (T, **untyped) -> T
    def apart: [T, S] (T, ?size: S) -> T
  end
RBS
LIB = "class P\n" + %w[either rest needs optional bounded two].map { "  def #{_1}(n, size: nil) = size || n\n" }.join + "  def listed(n, size: nil) = [size || n]\n  def inside(n, size: nil) = size ? size.first : n\n  def block(size: nil) = size || yield\n  def apart(n, size: nil) = n\nend\n"
form = ->(name, body, args: "size: 'x'", params: "**options", more: "", target: "Q#two") {
  [name, { "probe.rb" => "require_relative 'p_load'\n#{more}class Q < P\n  def two(#{params})\n    #{body}\n  end\nend\n", "p_load.rb" => LIB, "sig/p.rbs" => SIG }, "Q.new.two(#{args})", target]
}
CASES = [
  form.("sure: apart", "P.new.apart(1, **options)"),
  form.("either", "P.new.either(1, **options)"),
  form.("either, a keyword alone", "P.new.either(1, size: value)", params: "value", args: "'x'"),
  form.("either, a hash made here", "P.new.either(1, **{ size: value })", params: "value", args: "'x'"),
  form.("either, a local", "one = P.new.either(1, **options)\n    one"),
  form.("either, a positional splat", "P.new.either(*[1], **options)"),
  form.("either, on self", "either(1, **options)"),
  form.("rest", "P.new.rest(1, **options)"),
  form.("needs", "P.new.needs(1, **options)"),
  form.("optional", "P.new.optional(1, **options)"),
  form.("listed", "P.new.listed(1, **options)"),
  form.("inside", "P.new.inside(1, **options)", args: "size: ['x']"),
  form.("bounded", "P.new.bounded(1, **options)"),
  form.("block", "P.new.block(**options) { 1 }"),
  form.("two overloads", "P.new.two(1, **options)"),
  form.("super", "P.new.apart(1, **options)", more: "class R < P\n  def either(n, **options)\n    super(1, **options)\n  end\nend\n", target: "R#either").tap { _1[2] = "R.new.either(1, size: 'x')" }
].freeze
