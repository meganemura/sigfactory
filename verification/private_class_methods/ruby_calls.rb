# Which private class methods does Ruby itself call, and with what?
$got = []
class Cart
  class << self
    private
    def coerce(n) = ($got << [:coerce, n.class]; [n, 1])
    def exception(*a) = ($got << [:exception, a.map(&:class)]; RuntimeError.new("x"))
    def call(*a) = ($got << [:call, a.map(&:class)]; nil)
    def write(*a) = ($got << [:write, a.map(&:class)]; 1)
    def deconstruct_keys(k) = ($got << [:deconstruct_keys, k.class]; {a: 1})
    def deconstruct = ($got << [:deconstruct]; [1])
    def respond_to_missing?(n, p) = ($got << [:respond_to_missing?, n.class, p.class]; false)
    def _load(s) = ($got << [:_load, s.class]; 1)
    def to_proc = ($got << [:to_proc]; proc { })
    def each(*a) = ($got << [:each, a.size]; yield 1)
    def to_str = ($got << [:to_str]; "s")
    def to_ary = ($got << [:to_ary]; [1])
    def loud(text) = ($got << [:loud, text.class]; text)
    def inherited(k) = ($got << [:inherited, k.class]; super)
    def const_missing(n) = ($got << [:const_missing, n.class]; 1)
    def method_missing(n, *a) = ($got << [:method_missing, n.class, a.size]; 1)
    def json_creatable? = true
  end
end
t = ->(label, &b) { before = $got.size; r = (b.call rescue "#{$!.class}"); puts "#{label}: #{$got[before..].inspect}#{$got.size == before ? " (#{r.inspect[0, 40]})" : ""}" }
t.("1 + Cart") { 1 + Cart }
t.("raise Cart, 's'") { raise Cart, "s" }
t.("[1].each(&Cart)") { [1].each(&Cart) }
t.("$stderr = Cart; warn") { old = $stderr; $stderr = Cart; warn "x"; $stderr = old }
t.("case Cart in {a:}") { case Cart; in {a:} then 1; else 2; end }
t.("case Cart in [x]") { case Cart; in [x] then 1; else 2; end }
t.("Cart.respond_to?(:zz)") { Cart.respond_to?(:zz) }
t.("Marshal.load of a user class") { Marshal.load("\x04\bIu:\tCart\x06a\x06:\x06ET") }
t.("'a' + Cart") { "a" + Cart }
t.("[Cart].flatten") { [Cart].flatten }
t.("a, b = Cart") { a, b = Cart; a }
t.("Class.new(Cart)") { Class.new(Cart) }
t.("Cart::Nope") { Cart::Nope }
t.("Cart.nope(1)") { Cart.nope(1) }
t.("ObjectSpace finalizer") { o = Object.new; ObjectSpace.define_finalizer(o, Cart); o = nil; GC.start }
t.("trap") { old = trap("USR1", Cart); Process.kill("USR1", Process.pid); sleep 0.1; trap("USR1", old) }
t.("for x in Cart") { for x in Cart do end }
t.("Enumerator.new / to_enum") { Cart.to_enum(:each, 1, 2).first }
t.("instance_exec in another class") { Class.new { def self.go = Cart.instance_exec { loud(:sym) } }.go }
t.("string eval") { Cart.instance_eval("loud(1.5)") }
t.("def in a class_eval block") { Cart.class_eval { def self.z = loud([]) }; Cart.z }
t.("anonymous subclass with a def") { Class.new(Cart) { def self.z = loud({}) }.z }
t.("singleton_class.send(:public) then call") { Cart.singleton_class.send(%w[pub lic].join, :loud); Cart.loud(nil) }
