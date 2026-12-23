# frozen_string_literal: true

# Results that are the method's own object, and the ways another object may
# come back where the checker says `self`. Cases for bin/probe; run with
# `--env SIGFACTORY_SELF_RESULTS=1` for the types that say `self`.
OTHER = "class Other\n  def zed = :odd\n  def on(&run)\n    instance_exec(&run)\n    5\n  end\n  def hand(&run) = instance_exec(&run)\nend\n"
CASES = [
  # Controls that have to get a type with the switch.
  ["control: self", "class Q\n  def go = self\n  def get = go\nend\nclass Sub < Q\nend\n", "Sub.new.go", "Q#go"],
  ["control: tap", "class Q\n  def go = tap { 1 }\nend\nclass Sub < Q\nend\n", "Sub.new.go", "Q#go"],
  ["control: dup", "class Q\n  def go = dup\nend\nclass Sub < Q\nend\n", "Sub.new.go", "Q#go"],
  ["control: the class", "class Q\n  def self.go = self\nend\nclass Sub < Q\nend\n", "Sub.go", "Q.go"],
  # A copy of a class is another class.
  ["dup of the class", "class Q\n  def self.go = dup\nend\n", "Q.go", "Q.go"],
  ["clone of the class", "class Q\n  def self.go = clone\nend\n", "Q.go", "Q.go"],
  ["new of a dup of the class", "class Q\n  def self.go = dup\n  def self.get = go.new\nend\n", "Q.get", "Q.get"],
  ["new of a dup, spelled", "class Q\n  def self.get = Q.dup.new\nend\n", "Q.get", "Q.get"],
  ["dup in class << self", "class Q\n  class << self\n    def go = dup\n    def get = go.new\n  end\nend\n", "Q.get", "Q.get"],
  # Ruby's signature says self for one of the arguments.
  ["clamp", "class Q\n  include Comparable\n  def initialize(n) = @n = n\n  attr_reader :n\n  def <=>(other) = n <=> other.n\n  def go(x) = clamp(x, x)\nend\nclass Far\n  include Comparable\n  def n = 9\n  def <=>(other) = n <=> other.n\nend\n", "Q.new(1).go(Far.new)", "Q#go"],
  ["clamp of a number", "class Q\n  def go(x) = 5.clamp(x, 10)\nend\n", "Q.new.go(6.5)", "Q#go"],
  ["clamp of a number, called", "class Q\n  def go(x) = 5.clamp(x, 10)\n  def self.get = new.go(6.5)\nend\n", "Q.new.go(6.5)", "Q#go"],
  ["clamp of a number, a range", "class Q\n  def go(x) = 5.clamp(x..)\nend\n", "Q.new.go(6.5)", "Q#go"],
  ["unicode_normalize", "class Q < String\n  def go = unicode_normalize\nend\n", "Q.new(\"a\").go", "Q#go"],
  ["Array's own", "class Array\n  def filled(x) = push(x)\nend\nclass Q\n  def get = [\"a\"].filled(0)\nend\n", "Q.new.get", "Q#get"],
  ["String's own", "class String\n  def own = self\nend\nclass Q\n  def get = \"a\".own\nend\n", "Q.new.get", "Q#get"],
  ["Integer's own", "class Integer\n  def own = self\nend\nclass Q\n  def get = 1.own\nend\n", "Q.new.get", "Q#get"],
  # An exit in a block that another object runs.
  ["return self", "#{OTHER}class Q\n  def go\n    Other.new.on { return self }\n    self\n  end\nend\n", "Q.new.go", "Q#go"],
  ["break self", "#{OTHER}class Q\n  def go = Other.new.on { break self }\nend\n", "Q.new.go", "Q#go"],
  ["break self, kept", "#{OTHER}class Q\n  def go\n    x = Other.new.on { break self }\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["break [self]", "#{OTHER}class Q\n  def go = Other.new.on { break [self] }\nend\n", "Q.new.go", "Q#go"],
  ["the block's value", "#{OTHER}class Q\n  def go = Other.new.hand { self }\nend\n", "Q.new.go", "Q#go"],
  ["a local written there", "#{OTHER}class Q\n  def go\n    x = nil\n    Other.new.on { x = self }\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a local written there, self before", "#{OTHER}class Q\n  def go\n    x = self\n    Other.new.on { x = self }\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a list filled there", "#{OTHER}class Q\n  def go\n    x = [self]\n    Other.new.on { x << self }\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a list filled there, first", "#{OTHER}class Q\n  def go\n    x = [self]\n    Other.new.on { x.unshift(self) }\n    x.first\n  end\nend\n", "Q.new.go", "Q#go"],
  ["catch and throw", "#{OTHER}class Q\n  def go = catch(:a) { Other.new.on { throw :a, self } }\nend\n", "Q.new.go", "Q#go"],
  ["a call there, broken out", "#{OTHER}class Q\n  def zed = 1\n  def go = Other.new.on { break zed }\nend\n", "Q.new.go", "Q#go"],
  ["a call there, returned", "#{OTHER}class Q\n  def zed = 1\n  def go\n    Other.new.on { return zed }\n    2\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a call there, kept", "#{OTHER}class Q\n  def zed = 1\n  def go\n    x = 1\n    Other.new.on { x = zed }\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  # A block or a lambda kept, and run on another object.
  ["a lambda of self", "#{OTHER}class Q\n  def run = proc { self }\n  def go = Other.new.instance_exec(&run)\nend\n", "Q.new.go", "Q#go"],
  ["a lambda of a call", "#{OTHER}class Q\n  def zed = 1\n  def run = proc { zed }\n  def go = Other.new.instance_exec(&run)\nend\n", "Q.new.go", "Q#go"],
  ["a lambda in a local", "#{OTHER}class Q\n  def zed = 1\n  def go\n    run = proc { zed }\n    Other.new.instance_exec(&run)\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a lambda of self in a local", "#{OTHER}class Q\n  def go\n    run = proc { self }\n    Other.new.instance_exec(&run)\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a method as a block", "#{OTHER}class Q\n  def me = self\n  def go = Other.new.instance_exec(&method(:me))\nend\n", "Q.new.go", "Q#go"],
  # A parameter that holds self, read on another object.
  ["a parameter", "#{OTHER}class Q\n  def go = take(self)\n  def take(it) = Other.new.instance_eval { it }\nend\n", "Q.new.go", "Q#take"],
  ["a parameter, private", "#{OTHER}class Q\n  def go = take(self)\n\n  private\n\n  def take(one) = Other.new.instance_eval { one }\nend\n", "Q.new.go", "Q#take"],
  ["a parameter, a call on it", "#{OTHER}class Q\n  def zed = 1\n  def go = take(self)\n\n  private\n\n  def take(one)\n    v = Other.new.instance_eval { one.zed }\n    v\n  end\nend\n", "Q.new.go", "Q#take"],
  ["a keyword parameter, private", "#{OTHER}class Q\n  def go = take(one: self)\n\n  private\n\n  def take(one:) = Other.new.instance_eval { one }\nend\n", "Q.new.go", "Q#take"],
  # The place of a write behind letters of more than one byte.
  ["wide letters before the write", "#{OTHER}class Q\n  def go\n    \"日本語日本語\".size; me = self\n    v = Other.new.instance_eval { me }\n    v\n  end\nend\n", "Q.new.go", "Q#go"],
  # A family.
  ["an override gives a number", "class Q\n  def go = self\nend\nclass Sub < Q\n  def go = 5\nend\n", "Sub.new.go", "Q#go"],
  ["an override gives the parent", "class Q\n  def go = self\nend\nclass Sub < Q\n  def go = Q.new\nend\n", "Sub.new.go", "Sub#go"],
  ["a module's", "module M\n  def go = self\nend\nclass Q\n  include M\n  def get = go\nend\n", "Q.new.get", "Q#get"],
  ["module_function", "module M\n  module_function\n  def go = self\nend\nclass Q\n  include M\n  def get = go\nend\n", "Q.new.get", "Q#get"],
  ["module_function, called on the module", "module M\n  module_function\n  def go = self\nend\nclass Q\n  def get = M.go\nend\n", "Q.new.get", "Q#get"],
  ["define_method of an instance_method", "module M\n  def go = self\nend\nclass Q\n  define_method(:get, M.instance_method(:go))\n  def take = get\nend\n", "Q.new.take", "Q#take"],
  ["forwardable", "require \"forwardable\"\nclass In\n  def me = self\nend\nclass Q\n  extend Forwardable\n  def_delegators :@in, :me\n  def initialize = @in = In.new\n  def get = me\nend\n", "Q.new.get", "Q#get"],
  ["a delegator", "require \"delegate\"\nclass In\n  def me = self\nend\nclass Q < SimpleDelegator\n  def get = me\nend\n", "Q.new(In.new).get", "Q#get"],
  ["DelegateClass", "require \"delegate\"\nclass In\n  def me = self\nend\nclass Q < DelegateClass(In)\n  def get = me\nend\n", "Q.new(In.new).get", "Q#get"],
].freeze
