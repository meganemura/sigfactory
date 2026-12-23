# frozen_string_literal: true

# A value that leaves a block which another object runs, where the text gives
# `self` or a call on it. Cases for bin/probe, with and without
# `--env SIGFACTORY_SELF_RESULTS=1`. The judge of bin/probe takes `self` for
# any object, so read the class of the value beside it.
OTHER = "class Other\n  def zed = :odd\n  def go = self\n  def on(&run)\n    instance_exec(&run)\n    5\n  end\n  def fine\n    yield\n    5\n  end\nend\n"
Q = ->(body) { "#{OTHER}class Q\n  def zed = 1\n  def me = self\n  def go = self\n#{body.lines.map { "  #{_1}" }.join}end\n" }
def self.one(name, body, call = "Q.new.get", target = "Q#get") = [name, Q.(body), call, target]
CASES = [
  one("control: each", "def get\n  x = 1\n  [1].each { x = zed }\n  x\nend\n"),
  one("control: a yield", "def get\n  x = 1\n  Other.new.fine { x = zed }\n  x\nend\n"),
  one("control: each, self", "def get\n  x = self\n  [1].each { x = self }\n  x\nend\n"),
  one("a call, written", "def get\n  x = 1\n  Other.new.on { x = zed }\n  x\nend\n"),
  one("a call, returned", "def get\n  Other.new.on { return zed }\n  2\nend\n"),
  one("a call, returned from each in it", "def get\n  Other.new.on { [1].each { return zed } }\n  2\nend\n"),
  one("a call, by self.", "def get\n  x = 1\n  Other.new.on { x = self.zed }\n  x\nend\n"),
  one("a call, added", "def get\n  x = 1\n  Other.new.on { x = zed.then { _1 } }\n  x\nend\n"),
  one("a call, on the class", "def self.zed = 1\ndef self.get\n  x = 1\n  Kid.new.on { x = self.zed }\n  x\nend\nclass Kid < Other; end\n", "Q.get", "Q.get"),
  one("self, written", "def get\n  x = self\n  Other.new.on { x = self }\n  x\nend\n"),
  one("self, written by tap", "def get\n  x = self\n  Other.new.on { x = tap { 1 } }\n  x\nend\n"),
  one("self, written by a call", "def get\n  x = self\n  Other.new.on { x = go }\n  x\nend\n"),
  one("self, a lambda run there", "def get\n  x = self\n  run = -> { x = self }\n  Other.new.instance_exec(&run)\n  x\nend\n"),
  one("self, define_method", "def get\n  x = self\n  Other.define_method(:kept) { x = self }\n  Other.new.kept\n  x\nend\n"),
  one("self, define_method of a local block", "def get\n  x = self\n  run = proc { x = self }\n  Other.define_method(:kept, &run)\n  Other.new.kept\n  x\nend\n"),
  one("self, Class.new", "def get\n  x = self\n  Class.new { x = self }\n  x\nend\n"),
  one("self, a block through a splat", "def get\n  x = self\n  Other.new.public_send(:on) { x = self }\n  x\nend\n"),
  one("self, a block kept and run later", "def keep(&run) = @run = run\ndef get\n  x = self\n  keep { x = self }\n  Other.new.instance_exec(&@run)\n  x\nend\n"),
  one("self, an or-write", "def get\n  x = self\n  Other.new.on { x &&= self }\n  x\nend\n"),
  one("self, a loop's break there", "def get\n  x = self\n  Other.new.on { x = loop { break self } }\n  x\nend\n"),
  one("self, a rescue", "def get\n  x = self\n  begin\n    x = me\n  rescue\n    x = self\n  end\n  x\nend\n"),
  one("self, two tuples", "def get\n  x = self\n  Other.new.on { x, _ = self, 1 }\n  x\nend\n"),
  one("self, a private method's block", "def get = other { return self }\nprivate def other(&) = Other.new.instance_exec(&)\n"),
  one("a literal, written", "def get\n  x = 1\n  Other.new.on { x = zed || 2 }\n  x\nend\n"),
  one("copied by dup", "def get\n  x = self\n  [1].each { x = x.dup }\n  x\nend\n"),
  one("the class's dup in a local", "def self.get\n  x = self\n  x = x.dup\n  x\nend\n", "Q.get", "Q.get"),
  one("the class's dup, new", "def self.get\n  x = dup\n  x.new\nend\n", "Q.get", "Q.get"),
  one("another class's clone, new", "def get = Other.clone.new\n"),
  one("another class's clone, new, a call", "def get = Other.clone.new.zed\n"),
  one("a class's dup handed", "def get = made(Q.dup)\nprivate def made(it) = it.new\n"),
  one("allocate of a dup", "def get = Q.dup.allocate\n"),
].freeze
