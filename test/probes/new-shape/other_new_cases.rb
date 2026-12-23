# frozen_string_literal: true

# A new the checker cannot resolve whose arguments do not bind to an
# initialize: another new, or another initialize, may stand between them and
# pass it more.
base = "class C\n  def initialize(a, b)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1, 2)\n  def any(k) = k.new(\"s\")\nend\n"
CASES = [
  ["ON1 an extended module's new", "#{base}module M\n  def new(x) = super(x, 0)\nend\nC.extend(M)\n", "U.new.any(C).a", "C#a"],
  ["ON2 an extended module's new, later", "#{base}module M\n  def new(x) = super(x, 0)\nend\ndef on = C.extend(M)\n", "(on; U.new.any(C).a)", "C#a"],
  ["ON3 a module prepended to the singleton class", "#{base}module M\n  def new(x) = super(x, 0)\nend\ndef on = C.singleton_class.prepend(M)\n", "(on; U.new.any(C).a)", "C#a"],
  ["ON4 define_singleton_method", "#{base}def on = C.define_singleton_method(:new) { |x| super(x, 0) }\n", "(on; U.new.any(C).a)", "C#a"],
  ["ON5 an alias of new", "#{base}class C\n  class << self\n    alias make new\n    def new(x) = make(x, 0)\n  end\nend\n", "U.new.any(C).a", "C#a"],
  ["ON6 allocate and send", "#{base}class C\n  def self.new(x) = allocate.tap { _1.send(:initialize, x, 0) }\nend\n", "U.new.any(C).a", "C#a"],
  ["ON7 a new of a class below that is made", "#{base}def below = Class.new(C) { def self.new(x) = super(x, 0) }\n", "U.new.any(below).a", "C#a"],
  ["ON8 an initialize of a class below", "#{base}class S < C\n  def initialize(x) = super(x, 0)\nend\n", "U.new.any(S).a", "C#a"],
  ["ON9 an initialize of a class below that passes all", "#{base}class S < C\n  def initialize(x, y = 0) = super\nend\n", "U.new.any(S).a", "C#a"],
  ["ON10 an initialize of a class that is made", "#{base}def below = Class.new(C) { def initialize(x) = super(x, 0) }\n", "U.new.any(below).a", "C#a"],
  ["ON11 an initialize of a module mixed in ahead", "#{base}module M\n  def initialize(x) = super(x, 0)\nend\ndef on = C.prepend(M)\n", "(on; U.new.any(C).a)", "C#a"],
  ["ON12 a wrapper with a new of its own", "#{base}Maker = Struct.new(:to) do\n  def new(x) = to.new(x, 0)\nend\n", "U.new.any(Maker.new(C)).a", "C#a"],
  ["ON13 forwarded arguments", "#{base}class U\n  def all(k, ...) = k.new(...)\nend\n", "U.new.all(C, \"s\", 1).a", "C#a"],
  ["ON14 an unnamed rest", "#{base}class U\n  def all(k, *) = k.new(*)\nend\n", "U.new.all(C, \"s\", 1).a", "C#a"],
  ["ON15 an unnamed keyword rest", "class C\n  def initialize(a:)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(a: 1)\n  def all(k, **) = k.new(**)\nend\n", "U.new.all(C, a: \"s\").a", "C#a"],
  ["ON16 a parameter taken apart", "class C\n  def initialize((x, y), a)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new([1, 2], 1)\n  def any(k) = k.new([1, 2], \"s\")\nend\n", "U.new.any(C).a", "C#a"],
  ["ON17 a required one after an optional one", "class C\n  def initialize(x = 0, a)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1, 2)\n  def any(k) = k.new(\"s\")\nend\n", "U.new.any(C).a", "C#a"],
  ["ON18 a hash for an optional value beside a keyword", "class C\n  def initialize(a, k: 1)\n    @a = a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1)\n  def any(k) = k.new({ k: 2 })\nend\n", "U.new.any(C).a", "C#a"],
  ["ON19 a string key", "class C\n  def initialize(a, **rest)\n    @a = rest[\"x\"] || a\n  end\n  def a = @a\nend\nclass U\n  def go = C.new(1)\n  def any(k) = k.new(1, \"x\" => \"s\")\nend\n", "U.new.any(C).a", "C#a"],
  ["ON20 the method object, curried", "#{base}def make(k) = k.method(:new).curry(2)\n", "make(C)[\"s\"][0].a", "C#a"],
  ["ON21 a second def of new", "#{base}class C\n  def self.new(*args) = super(args[0], 0)\nend\n", "U.new.any(C).a", "C#a"],
  ["ON22 a new made by a delegator", "#{base}require \"forwardable\"\nclass Maker\n  extend Forwardable\n  def_delegator :C, :new\nend\nclass U\n  def two(k) = k.new(\"s\", 1)\nend\n", "U.new.two(Maker.new).a", "C#a"]
].freeze
