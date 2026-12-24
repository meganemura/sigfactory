# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Run with SIGFACTORY_PRIVATE_CLASS_METHODS=1; without it each row is untyped.
# A private class method's parameters are typed by the calls on self, so any
# other way to reach it, or to run it on a class below, keeps them untyped.
# $seen holds what the last call passed.
LOUD = "    $seen = text\n    text\n  end\n"
CART = "class Cart\n  def self.show = loud(\"a\")\n  def self.loud(text)\n#{LOUD}  private_class_method :loud\nend\n"
within = ->(line, text = CART) { text.sub("class Cart\n", "class Cart\n  #{line}\n") }
other = ->(body, more = "") { "#{CART}class Other\n  def self.go(k) = #{body}\n  def self.loud(x) = x\n#{more}end\n" }
row = ->(name, source, expression) { [name, source, "Cart.show; #{expression}; $seen", "Cart.loud"] }
CASES = [
  # What the rule types.
  row.("QC1 private_class_method with a symbol", CART, "1"),
  row.("QC2 private_class_method around the def", "class Cart\n  def self.show = loud(\"a\")\n  private_class_method def self.loud(text)\n#{LOUD}end\n", "1"),
  row.("QC3 private in the singleton class", "class Cart\n  class << self\n    def show = loud(\"a\")\n\n    private\n\n    def loud(text)\n#{LOUD}  end\nend\n", "1"),
  row.("QC4 a module", "module Cart\n  def self.show = loud(\"a\")\n  def self.loud(text)\n#{LOUD}  private_class_method :loud\nend\n", "1"),
  row.("QC5 a list of names", "class Cart\n  def self.show = loud(\"a\")\n  def self.loud(text)\n#{LOUD}  def self.soft = 1\n  private_class_method :soft,\n                       :loud\nend\n", "1"),
  row.("QC6 a subclass that passes another type", "#{CART}class Box < Cart\n  def self.go = loud(5)\nend\n", "Box.go"),
  row.("QC7 self written", within.("def self.go = self.loud(5)"), "Cart.go"),
  row.("QC8 a block of an iterator", within.("def self.go = [5].each { loud(_1) }"), "Cart.go"),
  # A name that something may call.
  row.("QC9 a symbol", within.("def self.go = send(:loud, 5)"), "Cart.go"),
  row.("QC10 a symbol on another line of the hiding call", CART.sub(":loud\n", ":loud\n  HOOK = :loud\n") + "class Other\n  def self.go(k) = k.send(Cart::HOOK, 5)\nend\n", "Other.go(Cart)"),
  row.("QC11 a method object", "#{CART}class Other\n  def self.go(k) = k.method(\"loud\").call(5)\nend\n", "Other.go(Cart)"),
  row.("QC12 an alias in the singleton class", "#{CART}class Cart\n  class << self\n    alias shout loud\n  end\nend\n", "Cart.shout(5)"),
  row.("QC13 a computed send in the class", within.("def self.go(n) = send(n, 5)"), "Cart.go(%w[lo ud].join)"),
  row.("QC14 a computed send in an instance method", within.("def go(n) = self.class.send(n, 5)"), "Cart.new.go(%w[lo ud].join)"),
  row.("QC15 a computed send in the superclass", "class Base\n  def self.go(n) = send(n, 5)\nend\n#{CART.sub("class Cart", "class Cart < Base")}", "Cart.go(%w[lo ud].join)"),
  row.("QC16 a computed send in an extended module", "module Runs\n  def go(n) = send(n, 5)\nend\n#{within.("extend Runs")}", "Cart.go(%w[lo ud].join)"),
  row.("QC17 a computed send in Module", "class Module\n  def go(n) = send(n, 5)\nend\n#{CART}", "Cart.go(%w[lo ud].join)"),
  row.("QC18 a computed send in Object", "class Object\n  def go(n) = send(n, 5)\nend\n#{CART}", "Cart.go(%w[lo ud].join)"),
  row.("QC19 a computed send on any receiver", "#{CART}class Other\n  def self.go(k, n) = k.send(n, 5)\nend\n", "Other.go(Cart, %w[lo ud].join)"),
  row.("QC20 a string of code", "#{CART}class Other\n  def self.go(k) = k.class_eval(\"loud(5)\")\nend\n", "Other.go(Cart)"),
  row.("QC21 a computed string of code", "#{CART}class Other\n  def self.go(k, c) = k.instance_eval(c)\nend\n", "Other.go(Cart, \"loud(5)\")"),
  # The method made public again.
  row.("QC22 public_class_method", "#{CART}class Box < Cart\n  public_class_method :loud\nend\nclass Other\n  def self.go(k) = k.loud(5)\nend\n", "Other.go(Box)"),
  row.("QC23 public_class_method of a computed name", "#{CART}class Box < Cart\n  def self.open(n) = public_class_method(n)\nend\nclass Other\n  def self.go(k) = k.loud(5)\nend\n", "Box.open(%w[lo ud].join); Other.go(Box)"),
  row.("QC24 public in the singleton class", "#{CART}class Box < Cart\n  class << self\n    public :loud\n  end\nend\nclass Other\n  def self.go(k) = k.loud(5)\nend\n", "Other.go(Box)"),
  row.("QC25 public_class_method on the class", "#{CART}Cart.public_class_method(:loud)\nclass Other\n  def self.go(k) = k.loud(5)\nend\n", "Other.go(Cart)"),
  # Self is another object than the checker reads.
  row.("QC26 class_eval beside a method of the name", other.("k.class_eval { loud(5) }"), "Other.go(Cart)"),
  row.("QC27 the same in the class, beside an instance method", within.("def go = self.class.class_eval { loud(5) }\n  def loud(x) = x"), "Cart.new.go"),
  row.("QC28 a def on the class", other.("nil", "  def self.make(k)\n    def k.shout = loud(5)\n    k.shout\n  end\n"), "Other.make(Cart)"),
  row.("QC29 the singleton class of the class", other.("nil", "  class << Cart\n    def shout = loud(5)\n  end\n"), "Cart.shout"),
  row.("QC30 a def by its constant", other.("nil", "  def Cart.shout = loud(5)\n"), "Cart.shout"),
  row.("QC31 a lambda", other.("nil", "  def self.make(k)\n    body = -> { loud(5) }\n    k.instance_exec(&body)\n  end\n"), "Other.make(Cart)"),
  row.("QC32 define_singleton_method", other.("k.define_singleton_method(:shout) { loud(5) }"), "Other.go(Cart); Cart.shout"),
  # Another method of the name in front of it.
  row.("QC33 a subclass overrides it", "#{CART}class Box < Cart\n  def self.loud(x) = super(5)\nend\n", "Box.show"),
  row.("QC34 a subclass overrides it in its singleton class", "#{CART}class Box < Cart\n  class << self\n    def loud(x) = super(5)\n  end\nend\n", "Box.show"),
  row.("QC35 a module prepended to the singleton class", "module Loud\n  def loud(x) = super(5)\nend\n#{within.("class << self\n    prepend Loud\n  end")}", "Cart.show"),
  row.("QC36 a module a subclass extends", "module Loud\n  def loud(x) = super(5)\nend\n#{CART}class Box < Cart\n  extend Loud\nend\n", "Box.show"),
  row.("QC37 a class made at run time", "#{CART}class Other\n  def self.go = Class.new(Cart) { def self.loud(x) = super(5) }\nend\n", "Other.go.show"),
  row.("QC38 a module it extends calls it", "module Loud\n  def go = loud(5)\n  def loud(x) = x\nend\n#{within.("extend Loud")}", "Cart.go"),
  row.("QC47 a def in class_eval", other.("k.class_eval { def self.shout = loud(5) }"), "Other.go(Cart); Cart.shout"),
  row.("QC48 a def in a class made at run time", other.("Class.new(k) { def self.shout = loud(5) }"), "Other.go(Cart).shout"),
  row.("QC49 the singleton class told by computed names", "#{CART}class Other\n  def self.go(k, a, b) = k.singleton_class.send(a, b)\n  def self.on(k) = k.loud(5)\nend\n", "Other.go(Cart, %w[pub lic].join, %w[lo ud].join); Other.on(Cart)"),
  # Ruby runs a hook itself.
  ["QC39 inherited", "class Cart\n  def self.show = inherited(\"a\")\n  def self.inherited(text)\n#{LOUD}  private_class_method :inherited\nend\n", "Cart.show; Class.new(Cart); $seen", "Cart.inherited"],
  ["QC40 method_added", "class Cart\n  def self.show = method_added(\"a\")\n  def self.method_added(text)\n#{LOUD}  private_class_method :method_added\nend\n", "Cart.show; Cart.define_method(:x) { 1 }; $seen", "Cart.method_added"],
  ["QC41 const_missing", "class Cart\n  def self.show = const_missing(\"a\")\n  def self.const_missing(text)\n#{LOUD}  private_class_method :const_missing\nend\n", "Cart.show; Cart::Nope; $seen", "Cart.const_missing"],
  ["QC42 respond_to_missing?", "class Cart\n  def self.show = respond_to_missing?(\"a\", true)\n  def self.respond_to_missing?(text, all)\n#{LOUD}  private_class_method :respond_to_missing?\nend\n", "Cart.show; Cart.respond_to?(:x); $seen", "Cart.respond_to_missing?"],
  ["QC43 const_added", "class Cart\n  def self.show = const_added(\"a\")\n  def self.const_added(text)\n#{LOUD}  private_class_method :const_added\nend\n", "Cart.show; Cart.const_set(:X, 1); $seen", "Cart.const_added"],
  ["QC44 method_undefined", "class Cart\n  def x = 1\n  def self.show = method_undefined(\"a\")\n  def self.method_undefined(text)\n#{LOUD}  private_class_method :method_undefined\nend\n", "Cart.show; Cart.undef_method(:x); $seen", "Cart.method_undefined"],
  row.("QC46 module_function", "module Cart\n  module_function\n\n  def show = loud(\"a\")\n  def go = [5].each { loud(_1) }\n  def loud(text)\n#{LOUD}  private_class_method :loud\nend\n", "Cart.go"),
  ["QC50 coerce", "class Cart\n  def self.show = coerce(\"a\")\n  def self.coerce(text)\n#{LOUD}  private_class_method :coerce\nend\n", "Cart.show; (1 + Cart rescue 0); $seen", "Cart.coerce"],
  ["QC51 method_missing", "class Cart\n  def self.show = method_missing(\"a\")\n  def self.method_missing(text)\n#{LOUD}  private_class_method :method_missing\nend\n", "Cart.show; Cart.zzz; $seen", "Cart.method_missing"],
  ["QC45 coerced by Ruby", "class Cart\n  def self.show = to_str(\"a\")\n  def self.to_str(text = 1)\n#{LOUD}  private_class_method :to_str\nend\n", "Cart.show; ('a' + Cart rescue 0); $seen", "Cart.to_str"]
].freeze
