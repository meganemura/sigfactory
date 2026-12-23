# frozen_string_literal: true

# A value of self that leaves a block which may run on another object: the
# method that gets the block runs it with instance_eval, defines a method
# with it, makes a class with it, or keeps it. The checker reads the block on
# the self around it. The controls only yield to the block, call it, or hand
# it on, and keep their type.
OTHER = <<~RUBY
  class Other
    def zed = :odd
    def fine
      yield
      5
    end
    def called(&run)
      return unless run
      run.call
      5
    end
    def on(&run) = fine(&run)
    def bare(&) = fine(&)
    def twice(&run)
      fine { run.call }
      5
    end
    def kept(&run)
      @run = run
      5
    end
  end
RUBY
Q = ->(body) { "#{OTHER}class Q\n  attr_reader :held\n  def zed = 1\n#{body.lines.map { "  #{_1}" }.join}end\n" }
def self.one(name, body, call = "Q.new.get", target = "Q#get") = [name, Q.(body), call, target]
CASES = [
  one("control: each", "def get\n  x = 1\n  [1].each { x = zed }\n  x\nend\n"),
  one("control: yield", "def get\n  x = 1\n  Other.new.fine { x = zed }\n  x\nend\n"),
  one("instance_eval, written", "def get\n  x = 1\n  Other.new.instance_eval { x = zed }\n  x\nend\n"),
  one("instance_eval, returned", "def get\n  Other.new.instance_eval { return zed }\n  2\nend\n"),
  one("instance_eval, body", "def get = Other.new.instance_eval { zed }\n"),
  one("instance_exec, written", "def get\n  x = 1\n  Other.new.instance_exec(1) { |_| x = zed }\n  x\nend\n"),
  one("Class.new, written", "def self.zed = 1\ndef self.get\n  x = 1\n  Class.new(Kid) { x = zed }\n  x\nend\nclass Kid\n  def self.zed = :odd\nend\n", "Q.get", "Q.get"),
  one("Class.new, hash", "def self.hash = \"a\"\ndef self.get\n  x = \"a\"\n  Class.new { x = hash }\n  x\nend\n", "Q.get", "Q.get"),
  one("Module.new, name", "def self.name = \"a\"\ndef self.get\n  x = \"a\"\n  Module.new { x = name }\n  x\nend\n", "Q.get", "Q.get"),
  one("Struct.new, members", "def self.members = 1\ndef self.get\n  x = 1\n  Struct.new(:a) { x = members }\n  x\nend\n", "Q.get", "Q.get"),
  one("Data.define, members", "def self.members = 1\ndef self.get\n  x = 1\n  Data.define(:a) { x = members }\n  x\nend\n", "Q.get", "Q.get"),
  one("class_eval", "def self.name = 1\ndef self.get\n  x = 1\n  Other.class_eval { x = name }\n  x\nend\n", "Q.get", "Q.get"),
  one("class_exec", "def self.name = 1\ndef self.get\n  x = 1\n  Other.class_exec { x = name }\n  x\nend\n", "Q.get", "Q.get"),
  one("define_method", "def get\n  x = 1\n  Other.define_method(:kept) { x = zed }\n  Other.new.kept\n  x\nend\n"),
  one("define_singleton_method", "def get\n  x = 1\n  it = Other.new\n  it.define_singleton_method(:kept) { x = zed }\n  it.kept\n  x\nend\n"),
  one("Q.dup.new", "def self.get\n  x = dup\n  x.new\nend\n", "Q.get", "Q.get"),
  one("clone.new", "def self.get = clone.new\n", "Q.get", "Q.get"),
  one("Q.dup.new elsewhere", "def get = Q.dup.new\n"),
  one("Q.dup.allocate", "def get = Q.dup.allocate\n"),
  one("Q.dup.new.zed", "def get = Q.dup.new.zed\n"),
  one("itself.new", "def get = Q.itself.new\n"),
  one("Q.dup in local", "def get\n  x = Q.dup\n  x\nend\n"),
  one("Class.new(Q).new", "def get = Class.new(Q).new\n"),
  one("control: called", "def get\n  x = 1\n  Other.new.called { x = zed }\n  x\nend\n"),
  one("control: handed on", "def get\n  x = 1\n  Other.new.on { x = zed }\n  x\nend\n"),
  one("control: bare", "def get\n  x = 1\n  Other.new.bare { x = zed }\n  x\nend\n"),
  one("control: twice", "def get\n  x = 1\n  Other.new.twice { x = zed }\n  x\nend\n"),
  one("control: each on untyped", "def get(them)\n  x = 1\n  them.each { x = zed }\n  x\nend\n", "Q.new.get([1])"),
  one("control: kept, a literal", "def get\n  x = 1\n  Other.new.kept { x = 2 }\n  x\nend\n"),
  one("kept", "def get\n  x = 1\n  Other.new.kept { x = zed }\n  x\nend\n"),
  one("control: ivar, each", "def get\n  [1].each { @held = zed }\n  2\nend\n", "Q.new.tap(&:get).held", "Q#held"),
  one("control: argument, each", "def get\n  [1].each { keep(zed) }\n  2\nend\nprivate def keep(it) = it\n", "1", "Q#keep"),
  one("control: transaction-like", "def get = Other.new.fine { return zed }\n"),
  one("lambda called", "def get\n  x = 1\n  run = -> { x = zed }\n  run.call\n  x\nend\n"),
  one("lambda as an argument", "def get\n  x = 1\n  Other.new.kept(&-> { x = zed })\n  x\nend\n"),
  one("a new thread", "def get\n  x = 1\n  Thread.new { x = zed }.join\n  x\nend\n"),
  one("proc { x = zed }", "def get\n  x = 1\n  run = proc { x = zed }\n  Other.new.kept(&run)\n  x\nend\n"),
  one("lambda { x = zed }", "def get\n  x = 1\n  run = lambda { x = zed }\n  Other.new.kept(&run)\n  x\nend\n"),
  one("Proc.new { x = zed }", "def get\n  x = 1\n  run = Proc.new { x = zed }\n  Other.new.kept(&run)\n  x\nend\n"),
  one("list filled", "def get\n  x = []\n  Other.new.kept { x << zed }\n  x\nend\n"),
  one("list filled, each", "def get\n  x = []\n  [1].each { x << zed }\n  x\nend\n"),
].freeze
