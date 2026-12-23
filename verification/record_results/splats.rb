# frozen_string_literal: true

# Does `**h` ever hand over the hash itself? Each row passes one hash by `**h`
# to a way Ruby has of taking arguments and asks whether what arrives is the
# same object. `Hash.new(h)` is the control: it keeps `h` as its default.
#
#   ruby splats.rb
H = { id: 1, name: "a" }
class Base; def initialize(*a, **k) = @got = k.empty? ? a.last : k; attr_reader :got; end
class Sub < Base; def initialize(h) = super(**h); end
class Sub2 < Base; def initialize(...) = super; end
def one(o) = o
def opt(o = nil) = o
def rest(*o) = o.last
def kw(**o) = o
def restkw(*a, **o) = o
def anon(**) = kw(**)
def anonpos(**) = one(**)
def fwd(...) = one(...)
def fwdr(...) = kw(...)
def y1 = yield(**H)
def y2(h) = yield(**h)
def blockarg(o, &b) = o
ruby2 = Module.new { ruby2_keywords def r2(*a) = one(*a); def one(o) = o }
class MM; def method_missing(n, *a, **k) = k.empty? ? a.last : k; def respond_to_missing?(*) = true; end
class MM2; def method_missing(n, *a) = a.last; def respond_to_missing?(*) = true; end
class MM3; ruby2_keywords def method_missing(n, *a) = Object.new.then { |x| def x.t(o) = o; x.t(*a) }; def respond_to_missing?(*) = true; end
CALLS = {
  "{ **h }" => ->(h) { { **h } }, "{ **h, }" => ->(h) { x = { **h, }; x }, "one(**h)" => ->(h) { one(**h) }, "opt(**h)" => ->(h) { opt(**h) }, "rest(**h)" => ->(h) { rest(**h) },
  "kw(**h)" => ->(h) { kw(**h) }, "restkw(**h)" => ->(h) { restkw(**h) }, "anon" => ->(h) { anon(**h) }, "anonpos" => ->(h) { anonpos(**h) }, "fwd" => ->(h) { fwd(**h) }, "fwdr" => ->(h) { fwdr(**h) },
  "one with a block" => ->(h) { blockarg(**h) { 1 } }, "one with &nil" => ->(h) { one(**h, &nil) }, "one(*[], **h)" => ->(h) { a = []; one(*a, **h) }, "rest(*a, **h)" => ->(h) { a = [1]; rest(*a, **h) },
  "yield" => ->(h) { y2(h) { |o| o } }, "yield kw" => ->(h) { y2(h) { |**o| o } }, "yield it" => ->(h) { y2(h) { it } }, "yield rest" => ->(h) { y2(h) { |*o| o.last } }, "yield _1" => ->(h) { y2(h) { _1 } },
  "proc.call" => ->(h) { proc { |o| o }.call(**h) }, "proc.()" => ->(h) { proc { |o| o }.(**h) }, "proc[]" => ->(h) { proc { |o| o }[**h] }, "lambda.call" => ->(h) { ->(o) { o }.call(**h) }, "lambda.yield" => ->(h) { ->(o) { o }.yield(**h) }, "lambda kw" => ->(h) { ->(**o) { o }.call(**h) },
  "send" => ->(h) { send(:one, **h) }, "public_send" => ->(h) { 1.then { Object.new.tap { |x| def x.t(o) = o }.public_send(:t, **h) } }, "__send__" => ->(h) { __send__(:one, **h) }, "method.call" => ->(h) { method(:one).call(**h) }, "method kw" => ->(h) { method(:kw).call(**h) }, "method.to_proc" => ->(h) { method(:one).to_proc.call(**h) }, "bind_call" => ->(h) { Object.instance_method(:one).bind_call(self, **h) },
  "new" => ->(h) { Sub.new(h).got }, "new ..." => ->(h) { Sub2.new(**h).got }, "new direct" => ->(h) { Base.new(**h).got },
  "[].push" => ->(h) { [].push(**h).last }, "[].append" => ->(h) { [].append(**h).last }, "[].unshift" => ->(h) { [].unshift(**h).first }, "[].concat" => ->(h) { [].concat([1], [h]).last && [].insert(0, **h).first }, "Array.new(1, **h)" => ->(h) { Array.new(1, **h).first }, "[**h]" => ->(h) { [**h].first }, "[1, **h]" => ->(h) { [1, **h].last }, "Array()" => ->(h) { Array.[](**h).first }, "Hash.new" => ->(h) { Hash.new(h).default },
  "Struct.new" => ->(h) { Struct.new(:id, :name).new(**h).id }, "Struct kw false" => ->(h) { Struct.new(:row, keyword_init: false).new(**h).row }, "Struct mixed" => ->(h) { Struct.new(:row, :x, keyword_init: false).new(**h).row }, "fill" => ->(h) { [1].fill(**h).first }, "itself" => ->(h) { h.fetch(:zz, **h) }, "dig" => ->(h) { [1].push(**h)[1] },
  "define_method" => ->(h) { o = Object.new; o.define_singleton_method(:t) { |x| x }; o.t(**h) }, "define_method kw" => ->(h) { o = Object.new; o.define_singleton_method(:t) { |**x| x }; o.t(**h) }, "method_missing kw" => ->(h) { MM.new.foo(**h) }, "method_missing" => ->(h) { MM2.new.foo(**h) }, "method_missing r2" => ->(h) { MM3.new.foo(**h) }, "ruby2_keywords" => ->(h) { Object.new.extend(ruby2).r2(**h) },
  "Fiber" => ->(h) { Fiber.new { |o| o }.resume(**h) }, "Fiber.yield" => ->(h) { Fiber.new { Fiber.yield(**h) }.resume }, "Thread.new" => ->(h) { Thread.new(**h) { |o| o }.value }, "throw" => ->(h) { catch(:a) { throw :a, **h } }, "instance_exec" => ->(h) { instance_exec(**h) { |o| o } }, "class_exec" => ->(h) { Object.class_exec(**h) { |o| o } }, "Enumerator" => ->(h) { Enumerator.new { |y| y.yield(**h) }.first }, "Enumerator <<" => ->(h) { Enumerator.new { |y| y.yield(1, **h) }.first.last }, "curry" => ->(h) { ->(o) { o }.curry.call(**h) }, ">>" => ->(h) { (->(o) { o } >> ->(o) { o }).call(**h) }, "o[**h]" => ->(h) { o = Object.new; def o.[](x) = x; eval("o[**h]") }, "to_enum" => ->(h) { o = Object.new; def o.t(x) = yield(x); o.to_enum(:t, **h).first }, "raise" => ->(h) { k = Class.new(StandardError) { def initialize(o) = @o = o; attr_reader :o }; begin; raise k, **h; rescue k => e; e.o; end }, "raise new" => ->(h) { k = Class.new(StandardError) { def initialize(o) = @o = o; attr_reader :o }; k.new(**h).o }, "tap/then" => ->(h) { 1.then { |x| one(**h) } }, "super" => ->(h) { k = Class.new { def t(o) = o }; Class.new(k) { def t(o) = super(**o) }.new.t(h) }, "zsuper kw" => ->(h) { k = Class.new { def t(o) = o }; Class.new(k) { def t(**o) = super }.new.t(**h) }, "p" => ->(h) { require "stringio"; o = $stdout; $stdout = StringIO.new; r = p(**h); $stdout = o; r }, "format" => ->(h) { format("%<id>s", **h) }, "Data" => ->(h) { Data.define(:id, :name).new(**h).to_h }, "ObjectSpace wm" => ->(h) { m = ObjectSpace::WeakMap.new; m[1] = h; m[1] && [].push(**h).first }, "refinement-free ==" => ->(h) { h.==(**h) }
}
puts RUBY_VERSION
same = CALLS.filter_map { |n, c| h = { id: 1, name: "a" }; r = (c.call(h) rescue "#{$!.class}: #{$!.message}"); [n, r.equal?(h) ? "SAME" : (r.is_a?(Hash) ? "copy" : r.inspect)] }
same.each { |n, s| puts "#{s} #{n}" if s != "copy" }
puts "#{same.count { _2 == "copy" }} copies of #{same.size}"
