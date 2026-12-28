Z = DATA.read.split("\n%%\n")
Z.each_with_index { |s, i| t = "class Z#{i}\n#{s.gsub(/^/, "  ")}\nend\n"
  begin; RubyVM::InstructionSequence.compile(t); rescue SyntaxError; warn "bad #{i}: #{$!.message.lines[1..3].join[0,200]}"; next; end
  File.write "/tmp/zoo/lib/z#{i}.rb", t }
__END__
def a = ()

def c; begin; end; end
def d; x = (); x; end
def e; ((())); end
def f; begin; rescue; end; end
def g; begin; ensure; end; end
def h; begin; rescue; else; end; end
def i; if x then else end; end
def j; case 1 when 1 then end; end
def k; case 1; in 1; end; end
def l; while false do end; end
def m; -> {}; end
def n; proc {}; end
def o; [()]; end
def p1; { a: () }; end
def q; return (); end
def r; return; end
def s; ;; end
def t; "#{}"; end
def u; :"#{}"; end
def v; /#{}/; end
def w; `#{}`; end
def y; (;); end
%%
def a(*) = b(*)
def b(*, **, &) = c(*, **, &)
def c(...) = d(...)
def d(a, (b, c), *e, f, g:, h: 1, **k); end
def dn(a, **nil); end
def e((a, *), (*, b)); end
def f(a = (), b = a) = b
def g(_, _, _a = 1) = _a
def h(&nil) = 1 if false
def i(if:, class: 1) = 1
%%
def a = 1.then { it }
def b = [1].map { _1 }
def c = [[1, 2]].map { |(a, b)| a }
def d = [[1, 2]].map { |a,| a }
def e = [1].each { |;x| x = 1 }
def f = [1].map { |a, b = a, *c, d: b, &e| d }
def g = [1].map(&:to_s).map(&method(:Integer))
def h = [1].each do end
def i = [1].map { next }
def j = [1].map { break }
def k = [1].map { redo if false; 1 }
def l = for i in [1] do end
def m; for a, (b, *c) in [[1, [2]]] do b end; b; end
def n; for @x in [1]; end; @x; end
%%
A, B = 1, 's'
C, (D, *E) = 1, [2, 3]
F ||= 1
self::G = 1
H = I = 2
J = begin; 1; end
K = if A then 1 else nil end
L = [*1..3, *[4]].freeze
M = { **{ a: 1 }, 'b': 2, "c#{1}": 3 }
N = ->(x) { x }
O = __FILE__
P = __LINE__
Q = __method__
R = <<~A + <<~B
  a
A
  b
B
S = ?a
T = %i[a b]
U = 1r
V = 2i
W = 1.5ri
X = 'a' 'b'
Y = (1..)
Z = (..1)
def a = [A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, V, W, X, Y, Z]
def b = V
def c = W
def d = Z
def e = L
def f = M
%%
def a(v)
  case v
  in [Integer => a, *] if false then 1
  end rescue nil
end rescue nil
def b(v)
  case v
  in { a:, **nil } then a
  in { b: { c: [_, *d] }, **e } then [d, e]
  in [*, 1, *post] then post
  in ^v then 1
  in ^(1 + 1) then 2
  in 1.. | ..0 then 3
  in String | Symbol => s unless s.empty? then s
  in Z4(x:) then x
  in Z4[x] then x
  in [] then []
  in {} then {}
  in nil
  else
  end
end
def c(v) = v in { a: Integer }
def d(v)
  v => { a: }
  a
end
def e(v) = (v in [x]) && x
%%
def a; x = 1 if false; x; end
def b; x ||= 1; end
def c; @x ||= begin; 1; end; end
def d; @h ||= Hash.new { |h, k| h[k] = d }; end
def e; self.x ||= 1; end
def f; x[1] ||= 1; end
def g; x&.y ||= 1; end
def h; self.class::X ||= 1; end
def i; $g ||= 1; end
def j; @@c ||= 1; end
def k; ::Z9 ; rescue NameError; 1; end
def l; a, self.x, @b, $c, @@d, e[0], *f = 1; end
def m; *, a = [1, 2]; a; end
def n; a, = [1]; a; end
def o; *a = 1; a; end
def q; (a, b), c = [1, 2], 3; [a, b, c]; end
def r; a = *nil; a; end
def s; a = 1, 2; a; end
def t; a = b = c = 1; end
def u; a = [b = 1, b]; end
def v; x&.y = 1; end
def x = @xx
attr_writer :x
%%
def a; yield; end
def b(&b) = b&.call
def c; 1; end
def d; block_given? ? yield : nil; end
def e; super; end
def f; super(); end
def g(*) = super
def h; super { |x| x }; end
def i; defined?(super) && super; end
def j; defined?(yield); end
def k; defined?(@a); end
def l; alias m l; end
def m; undef n; end
def n; def o; 1; end; end
def self.p; class << self; def q = 1; end; end
def r; Class.new { def a = 1 }; end
def s; Module.new do; def b = 1; end; end
class << self
  def t = 1
  attr_reader :u
  private def v = 2
  alias w t
end
alias x a
alias_method :y, :b
alias $new $stdout
undef_method :x
undef y
%%
END { 1 }
def a; begin; 1; end while false; end
def b; begin; 1; end until true; end
def c; 1 while false; end
def d; loop {}; end
def e; loop do next; end; end
def f; begin; raise; rescue => @e; end; end
def g; begin; raise; rescue *[ArgumentError], TypeError => e.x; end; end
def h; begin; raise; rescue => a[0]; end; end
def i; begin; 1; rescue; 2; else; 3; ensure; 4; end; end
def j; Integer('a') rescue return 1; end
def k; begin; 1; rescue; retry; end; end
def l; return 1, 2; end
def m; return *[1]; end
def n; return({ a: 1 }); end
def o; not true; end
def p; !(); end
def q; not(); end
def r; true and false or nil; end
def s; 1 || (return 2); end
def t; raise and 1; end
def u; if (a = 1) && (b = 2) then a + b end; end
def v; end
def w; if /a/ =~ 'a' then $~ end; end
def x; if /(?<n>a)/ =~ 'a' then n end; end
def y; unless true then 1 else 2 end; end
def z; true ? () : (); end
%%
private
def a = 1
public
def b = a
private(def c = 1)
private attr_accessor :d, :e
private_class_method def self.f = 1
module_function rescue nil
protected def g = 1



def +(o) = 1
def -@ = 1
def ! = false
def [](*a) = 1
def []=(a, b); end
def ==(o) = true
def =~(o) = nil
def `(x) = x
def call(...) = nil
def k = self.()
def l = self[]
def m = (self[] = 1, 2)
def n = -self
def o = !self
def q = `a`
def class = 1
def r = self.class
def s = self::a rescue 1
def if = 1
def t = self.if
def Upper(x) = x
def u = Upper 1
def ünï = 1
def v = ünï
def w? = true
def w! = 1
def w=(x); end
def x = self.w = 1
%%
def a = "a#{1}b#{:c}#{nil}"
def b = "a" "b#{1}"
def c = :"a b"
def d = %w[a #{1} b]
def e = %W[a#{1} b]
def f = <<~X.lines.map(&:strip)
  a
    b #{1}
X
def g = "\xff"
def h = "\u{1F600}"
def i = /a#{1}b/xmi
def j = /a/o.match?("a")
def k = ?\C-a
def l = 0b11 + 0o7 + 0xff + 1_000
def m = 1e3
def n = 1...2
def o = ("a".."c")
def p = { "a": 1, a => 2, b: }
def q = { x:, y: }
def r = foo(x:)
def x = 1
def y = 2
def foo(x:) = x
def s = [1, 2,]
def t = foo(**{ x: 1 })
def u = puts(*[], **{})
def v = [*nil]
def w = { **nil }
def z = "a".then do |x| x end
%%
Point = Struct.new(:x) do
  def y = x
  Inner = 1
end
D = Data.define
E = Data.define(:a) { def b = a }
class F < Struct.new(:z); def g = z; end
class G < (true ? Object : String); def h = 1; end
class H < Class.new(StandardError) { def i = 1 }; end
class ::Z11Top; end
class self::J; end
module K; extend self; def l = 1; end
module L; module_function; def m = 1; end
module M; refine(String) { def n = 1 }; end
class N; include K, L; prepend M; extend K; end
def o = Point.new(1).y
def p = E.new(a: 1).b
def q = N.new.l
def r = L.m
def s = H.new.i
class O; class << self; class << self; def t = 1; end; end; end
class P; def self.method_missing(n, ...) = 1; def self.respond_to_missing?(*) = true; end
def u = P.foo
class Q; def method_missing(n, *a, &b) = n; def respond_to_missing?(n, p = false) = true; end
def v = Q.new.foo
%%
if RUBY_VERSION > "3"
  def a = 1
else
  def a = 's'
end
[1, 2].each { |i| define_method(:"b#{i}") { i } }
%w[c d].each do |n|
  class_eval <<~RUBY, __FILE__, __LINE__ + 1
    def #{n} = 1
  RUBY
end
class_eval { def e = 1 }
instance_eval { def f = 1 }
send(:define_method, :g) { 1 }
eval "def h = 1"
def i = eval("1")
def j = instance_eval { 1 }
def k = instance_exec(1) { |x| x }
def l = binding
def m = method(:a).call
def n = method(:a).unbind.bind(self).call
def o = public_send(:a)
def q = ObjectSpace.each_object(Class).first
def r = catch { |t| throw t, 1 }
def s = Fiber.new { Fiber.yield 1; 2 }.resume
def t = Ractor rescue 1
def u = Thread.current[:a]
def v = [1].lazy.map { |x| x }.first(1)
def w = Enumerator.new { |y| y << 1 }.next
def x = [3].sort_by! { |x| -x }.freeze
def y = (1..3).each_entry.to_a
