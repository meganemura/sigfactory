sig = <<~RBS
  class P
    def pair: [T] (T, ?T) -> T
    def many: [T] (*T) -> T
    def either: [T] (T, ?size: T) -> T
    def text: [T] (T, ?size: T) -> ::Array[T] | (::Integer, ::Integer) -> ::Array[::Integer]
    def hold: [T] (T, ?size: ^() -> T) -> T
    def alias_: [T] (T, ?size: box[T]) -> T
    def blk: [T] (T) ?{ () -> T } -> T
    def fold: [T] (T) { (T) -> T } -> T
    def self.make: [T] (T, ?size: T) -> T
    type box[T] = ::Array[T] | T
  end
  class Box[E]
    def initialize: (E, ?size: E) -> void
    def value: () -> E
    def self.of: [E] (E, ?size: E) -> Box[E]
  end
RBS
lib = "class P\n  def pair(n, o = nil) = o || n\n  def many(*n) = n.last\n  def either(n, size: nil) = size || n\n  def text(n, m = nil, size: nil) = [size || n]\n  def hold(n, size: nil) = size ? size.call : n\n  def alias_(n, size: nil) = size || n\n  def blk(n) = block_given? ? yield : n\n  def fold(n) = yield(n)\n  def self.make(n, size: nil) = size || n\nend\nclass Box\n  attr_reader :value\n  def initialize(n, size: nil) = @value = size || n\n  def self.of(n, size: nil) = new(n, size: size)\nend\n"
form = ->(name, body, params: "**options", args: "size: 'x'", more: "") { [name, { "probe.rb" => "require_relative 'p_load'\nclass Q < P\n#{more}  def two(#{params})\n    #{body}\n  end\nend\n", "p_load.rb" => lib, "sig/p.rbs" => sig }, "Q.new.two(#{args})", "Q#two"] }
CASES = [
  form.("positional", "pair(1, x)", params: "x", args: "'x'"),
  form.("splat untyped", "pair(1, *x)", params: "*x", args: "'x'"),
  form.("anonymous splat", "pair(1, *)", params: "*", args: "'x'"),
  form.("anonymous many", "many(1, *)", params: "*", args: "'x'"),
  form.("anonymous keywords", "either(1, **)", params: "**"),
  form.("forward all", "either(1, ...)", params: "..."),
  form.("forward all pos", "pair(1, ...)", params: "...", args: "'x'"),
  form.("hash to positional", "pair(1, **options)", args: "size: 'x'"),
  form.("many hash", "many(1, **options)", args: "size: 'x'"),
  form.("overloads", "text(1, **options)"),
  form.("proc", "hold(1, **options)", args: "size: -> { 'x' }"),
  form.("alias", "alias_(1, **options)"),
  form.("block pass", "blk(1, &b)", params: "&b", args: "{ 'x' }").tap { _1[2] = "Q.new.two { 'x' }" },
  form.("anonymous block", "blk(1, &)", params: "&", args: "").tap { _1[2] = "Q.new.two { 'x' }" },
  form.("fold untyped", "fold(1) { |n| x }", params: "x", args: "'x'"),
  form.("fold branch", "fold(1) { |n| x.nil? ? 2 : x }", params: "x", args: "'x'"),
  form.("singleton", "P.make(1, **options)"),
  form.("new", "Box.new(1, **options).value"),
  form.("new, a local", "box = Box.new(1, **options)\n    box.value"),
  form.("of", "Box.of(1, **options).value"),
  form.("chain", "either(1, **options).succ", args: "size: 'x'"),
  form.("ivar", "@a = either(1, **options)\n    @a"),
  form.("return", "return either(1, **options)"),
  form.("hash value", "{ a: either(1, **options) }.fetch(:a)"),
  form.("interpolation sure", '"#{either(1, **options)}"'),
  form.("argument", "pair(either(1, **options), 2)"),
  form.("or", "either(1, **options) || 2"),
  form.("case", "case 1\n    when 1 then either(1, **options)\n    else 2\n    end"),
  form.("literal keyword too", "either(1, size: 2, **options)"),
  form.("mixed splats", "either(1, **{ size: 2 }, **options)"),
  form.("safe navigation", "self&.either(1, **options)")
].freeze
