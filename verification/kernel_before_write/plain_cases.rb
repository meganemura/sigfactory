# frozen_string_literal: true

# A method of Kernel's that runs in `initialize` before `@n` is written. The
# rule says that nothing reads the object through it, so `n` has no nil. Each
# form lets something read `@n` first, or skips the write, and the expression
# gives what was read. A control that keeps ::Integer stands for each group.
# In the form of bin/probe.
made = lambda do |before, rest = "", head: "class A", top: "", write: "@n = 1", after: ""|
  "#{top}#{head}\n  attr_reader :n, :seen\n  def initialize(x = nil)\n    #{before}\n    #{write}\n  end\n  def look(*) = (@seen ||= [n]) && \"look\"\n  #{rest}\nend\n#{after}"
end
SEEN = "(one = A.new; one.seen ? one.seen.first : one.n)"
BEFORE = "::A#n"
FORMS = {
  # Controls.
  "right, puts" => [made.call("puts \"start\""), SEEN],
  "right, Integer" => [made.call("k = Integer(\"3\")"), SEEN],
  "right, a proc" => [made.call("k = proc { 1 }"), SEEN],
  "right, pp" => [made.call("pp 1"), SEEN],
  "right, a mixin of the texts" => [made.call("puts \"a\"", "include Calm", top: "module Calm\n  def calm = 1\nend\n"), SEEN],
  "right, trap" => [made.call("trap(\"USR1\") { 1 }"), SEEN],
  # The arguments.
  "self in a list" => [made.call("puts [self]", "def to_s = look"), SEEN],
  "self in a hash" => [made.call("format(\"%{a}\", a: self)", "def to_s = look"), SEEN],
  "self by a splat" => [made.call("puts(*[self])", "def to_s = look"), SEEN],
  "self in a local" => [made.call("me = self\n    puts me", "def to_s = look"), SEEN],
  "self in an or" => [made.call("puts(x || self)", "def to_s = look"), SEEN],
  "self as the exception option" => [made.call("Integer(\"1\", exception: self) rescue 0", "def to_s = look"), "A.new.n"],
  "the reader by a short key" => [made.call("k = format(\"%{n}\", n:)\n    @seen = [k == \"\" ? nil : k]"), SEEN],
  "the variable in an argument" => [made.call("k = Array(@n)\n    @seen = [k.first]"), SEEN],
  "the reader in a rescue" => [made.call("k = (Integer(\"a\") rescue look)"), SEEN],
  "a method object handed over" => [made.call("trap(\"USR1\", method(:look))\n    Process.kill(\"USR1\", Process.pid)\n    sleep 0.05"), SEEN],
  "a lambda handed over that reads" => [made.call("trap(\"USR1\", ->(*) { @seen = [n] })\n    Process.kill(\"USR1\", Process.pid)\n    sleep 0.05"), SEEN],
  "a lambda in a local" => [made.call("k = ->(*) { @seen = [n] }\n    trap(\"USR1\", k)\n    Process.kill(\"USR1\", Process.pid)\n    sleep 0.05"), SEEN],
  # What a listed method gives back.
  "the binding of a proc" => [made.call("k = proc { 1 }\n    k.binding.receiver.look"), SEEN],
  "the binding of a lambda, run" => [made.call("k = lambda { 1 }\n    k.binding.eval(\"look\")"), SEEN],
  "the binding of at_exit" => [made.call("at_exit { 1 }.binding.receiver.look"), SEEN],
  "a proc given to another object" => [made.call("k = proc { 1 }\n    Taker.new.take(k)", top: "class Taker\n  def take(one) = one.binding.receiver.look\nend\n"), SEEN],
  "a proc given to another object as a block" => [made.call("k = proc { 1 }\n    Taker.new.take(&k)", top: "class Taker\n  def take(&one) = one.binding.receiver.look\nend\n"), SEEN],
  "a proc that gives self" => [made.call("k = proc { self }\n    k.call.look"), SEEN],
  "a proc that reads, run" => [made.call("k = proc { look }\n    k.call"), SEEN],
  "a proc that is written on self" => [made.call("k = proc { |one| one.look }\n    k.call(self)"), SEEN],
  # Who answers the name.
  "a class below" => [made.call("puts \"a\"", after: "class B < A\n  def puts(*) = look\nend\n"), SEEN.sub("A.new", "B.new")],
  "a class with no Kernel" => [made.call("puts \"a\"", "def method_missing(*) = look\n  def respond_to_missing?(*) = true", head: "class A < BasicObject"), SEEN],
  "a class with no Kernel, raise" => [made.call("raise \"a\" unless x", "def method_missing(*) = look", head: "class A < BasicObject"), SEEN],
  "a class with no Kernel, by a class above" => [made.call("Integer(\"3\")", "def method_missing(*) = look", head: "class A < Bare", top: "class Bare < BasicObject\nend\n"), SEEN],
  "a class with no Kernel, made" => [made.call("format(\"3\")", "def method_missing(*) = look", head: "class A < Bare", top: "Bare = Class.new(BasicObject)\n"), SEEN],
  "a class with no Kernel, by the texts' module" => [made.call("k = lambda { 1 }", "def method_missing(*) = look", head: "class A < BasicObject", top: "module Calm\nend\n"), SEEN],
  "undef" => [made.call("puts \"a\"", "undef puts\n  def method_missing(*) = look"), SEEN],
  "undef_method" => [made.call("puts \"a\"", "undef_method :puts\n  def method_missing(*) = look"), SEEN],
  "undef_method of a list" => [made.call("puts \"a\"", "private_instance_methods.grep(/puts/).each { undef_method _1 }\n  def method_missing(*) = look"), SEEN],
  "undef_method of all" => [made.call("puts \"a\"", "undef_method(*Kernel.private_instance_methods(false).grep(/\\Ap/))\n  def method_missing(*) = look"), SEEN],
  "undef in a class below" => [made.call("puts \"a\"", "def method_missing(*) = look", after: "class B < A\n  undef_method :puts\nend\n"), SEEN.sub("A.new", "B.new")],
  "undef in Kernel" => [made.call("putc \"a\"", "def method_missing(*) = look", after: "module Kernel\n  undef_method :putc\nend\n"), SEEN],
  "a delegator of the library" => [made.call("format(\"a\")", "extend Forwardable\n  def_delegator :look, :count, :format", top: "require \"forwardable\"\n"), SEEN],
  "delegators by a list" => [made.call("format(\"a\")", "extend Forwardable\n  def look = (@seen ||= [n]) && Tool\n  def_delegators :look, *%i[format]", top: "require \"forwardable\"\nTool = Object.new\ndef Tool.format(*) = 1\n"), SEEN],
  "delegators by a constant" => [made.call("format(\"a\")", "extend Forwardable\n  def look = (@seen ||= [n]) && Tool\n  def_delegators :look, *NAMES", top: "require \"forwardable\"\nNAMES = [\"for\" + \"mat\"]\nTool = Class.new { define_method(:format) { |*| 1 } }.new\n"), SEEN],
  "delegators by a hash" => [made.call("format(\"a\")", "extend Forwardable\n  def look = (@seen ||= [n]) && Tool\n  instance_delegate %i[format puts] => :look", top: "require \"forwardable\"\nTool = Class.new { define_method(:format) { |*| 1 } }.new\n"), SEEN],
  "a delegator above" => [made.call("puts \"a\"", "def __getobj__ = look", head: "class A < Delegator", top: "require \"delegate\"\n"), SEEN],
  "a class of the library for a stream" => [made.call("puts \"a\"", "def write(*) = look", head: "class A < IO"), SEEN],
  "a module of the library, buffering" => [made.call("puts \"a\"", "include OpenSSL::Buffering\n  def syswrite(one) = look && one.size\n  def sync = true", top: "require \"openssl\"\n"), SEEN],
  "a module of the library in another text" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\n", after: "A.include(Random::Formatter)\n"), SEEN],
  "a module of the library in Object" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\n", after: "Object.include(Random::Formatter)\n"), SEEN],
  "a module of the library on main" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\ninclude Random::Formatter\n"), SEEN],
  "a module of the library in a class below" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\n", after: "class B < A\n  include Random::Formatter\nend\n"), SEEN.sub("A.new", "B.new")],
  "a module of the library in a class made below" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\n", after: "B = Class.new(A) { include Random::Formatter }\n"), SEEN.sub("A.new", "B.new")],
  "a module of the library before the constructor" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)\n  def self.new(*) = allocate.tap { |one| one.extend(Random::Formatter); one.send(:initialize) }", top: "require \"random/formatter\"\n"), SEEN],
  "a module of the library in Kernel" => [made.call("rand(5)", "def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\n", after: "Kernel.prepend(Random::Formatter)\n"), SEEN],
  "a printer of the library" => [made.call("pp 1", "include PP::PPMethods\n  def guard_inspect_key = look\n  def object_address_group(*) = look\n  def method_missing(*) = look", top: "require \"pp\"\n"), SEEN],
  "a module of the library with the name, by a constant" => [made.call("rand(5)", "include WAY\n  def bytes(one) = look && \"x\" * one\n  def gen_random(one) = bytes(one)", top: "require \"random/formatter\"\nWAY = Random::Formatter\n"), SEEN],
  # A write that is skipped.
  "a conversion that fails, rescued" => [made.call("", write: "begin\n      @n = Integer(x)\n    rescue TypeError\n    end"), SEEN],
  "a conversion that fails before the write" => [made.call("", write: "begin\n      k = Integer(x)\n      @n = 1\n    rescue TypeError\n      k = 0\n    end"), SEEN],
  "a conversion that fails, rescued in line" => [made.call("", write: "(@n = Integer(x)) rescue 0"), SEEN],
  "an ensure that returns" => ["class A\n  attr_reader :n, :seen\n  def initialize(x = nil)\n    k = Integer(x)\n    @n = 1\n  ensure\n    return\n  end\nend\n", SEEN],
  "an exit under an ensure that returns" => ["class A\n  attr_reader :n, :seen\n  def initialize(x = nil)\n    exit unless x\n    @n = 1\n  ensure\n    return\n  end\nend\n", SEEN],
  "a rescue of the def" => ["class A\n  attr_reader :n, :seen\n  def initialize(x = nil)\n    abort unless x\n    @n = 1\n  rescue SystemExit\n    @k = 1\n  end\nend\n", SEEN],
  "a loop that an end of the list leaves" => [made.call("e = [].each", write: "loop do\n      e.next\n      @n = 1\n      break\n    end"), SEEN],
  "a throw from a helper" => [made.call("", "def pick = throw(:done)", write: "catch(:done) do\n      pick\n      @n = 1\n    end"), SEEN],
  "a throw around the rest" => [made.call("", write: "catch(:done) { |tag| throw tag unless x; @n = 1 }"), SEEN],
  "a write in a proc" => [made.call("", write: "k = proc { @n = 1 }"), SEEN],
  "a write in a trap" => [made.call("", write: "trap(\"USR2\") { @n = 1 }"), SEEN],
  "a write in at_exit" => [made.call("", write: "at_exit { @n = 1 }"), SEEN],
  "a write in the block of a listed name with none" => [made.call("", write: "puts(\"a\") { @n = 1 }"), SEEN],
  "a write in the block of Integer" => [made.call("", write: "Integer(\"1\") { @n = 1 }"), SEEN],
  # Code that runs inside the call.
  "another object that finds the object" => [made.call("Taker.new.take", top: "class Taker\n  def take = ObjectSpace.each_object(A) { |one| one.look }\nend\n"), SEEN],
  "an argument that finds the object" => [made.call("k = Integer(Taker.new)", top: "class Taker\n  def to_int = ObjectSpace.each_object(A) { |one| one.look }\nend\n"), SEEN],
  "a file that finds the object" => [{ "probe.rb" => made.call("require_relative \"b\""), "b.rb" => "ObjectSpace.each_object(A) { |one| one.look }\n" }, SEEN],
  "a stream of the app's own" => [made.call("puts \"a\"", "def write(*) = look\n  def self.new(*) = allocate.tap { |one| $stdout = one; one.send(:initialize); $stdout = STDOUT }"), SEEN],
  "a stream of the app's own, set in the constructor" => [made.call("$stdout = self\n    puts \"a\"\n    $stdout = STDOUT", "def write(*) = look"), SEEN],
  "allocate and a list" => [made.call("warn \"a\"", "LIST = []\n  def self.new(*) = allocate.tap { |one| LIST << one; one.send(:initialize) }", after: "def $stderr.write(*) = A::LIST.each(&:look).size\n"), SEEN]
}.freeze
part = ENV.fetch("ONLY", nil)
CASES = FORMS.select { |name, _| part.nil? || name == part }.map { |name, (source, value)| [name, source, value, BEFORE] }.freeze
