# frozen_string_literal: true

# A call may run a block it is handed as the body of a class or an object
# (`owner.class_eval(&body)`). The block is written in some text, so what it
# defines is there to read. Each case gives Q#get another body, or its
# variable another value, by such a block. The controls hand a block that
# defines nothing Q answers, so their type stands.
GO = "class Go\n  def self.on(owner, &body) = owner.class_eval(&body)\n  def self.in(owner, *given, &body) = owner.instance_exec(*given, &body)\n" \
     "  def self.held(owner, body) = owner.class_exec(&body)\nend\n"
PLAIN = "class Q\n  def get = 1\n  def other = \"a\"\nend\n"
SPLIT = "class Base\n  def get = 1\nend\nclass Q < Base\n  def twice = get\nend\n"
RUNS = "Late.go; Q.new.get"

late = ->(body, before = "") { "#{GO}#{PLAIN}#{before}class Late\n  def self.go = #{body}\nend\n" }
CASES = [
  ["control", late.call("Go.on(Q) { get_ready }"), "Q.new.get"],
  ["control def of another name", late.call("Go.on(Q) { def set = 2 }"), RUNS],
  ["def", late.call("Go.on(Q) { def get = \"x\" }"), RUNS],
  ["define_method", late.call("Go.on(Q) { define_method(:get) { \"x\" } }"), RUNS],
  ["define_method by a computed name", late.call("Go.on(Q) { define_method([\"g\", \"et\"].join) { \"x\" } }"), RUNS],
  ["attr_reader", late.call("Go.on(Q) { attr_reader :get }"), RUNS],
  ["alias", late.call("Go.on(Q) { alias get other }"), RUNS],
  ["alias_method", late.call("Go.on(Q) { alias_method :get, :other }"), RUNS],
  ["class_eval of a string in the block", late.call("Go.on(Q) { class_eval(\"def get = :x\") }"), RUNS],
  ["send of a definer in the block", late.call("Go.on(Q) { send(:define_method, :get) { \"x\" } }"), RUNS],
  ["prepend in the block", late.call("Go.on(Q) { prepend Loud }", "module Loud\n  def get = \"x\"\nend\n"), RUNS],
  ["include in the block", "#{GO}#{SPLIT}module Loud\n  def get = \"x\"\nend\nclass Late\n  def self.go = Go.on(Q) { include Loud }\nend\n", "Late.go; Q.new.twice", "Q#twice"],
  ["extend in the block of an object", late.call("Q.new.tap { |one| Go.in(one) { extend Loud } }.get", "module Loud\n  def get = \"x\"\nend\n"), "Late.go"],
  ["def on an object", late.call("Q.new.tap { |one| Go.in(one) { def get = \"x\" } }.get"), "Late.go"],
  ["define_singleton_method on an object", late.call("Q.new.tap { |one| Go.in(one) { define_singleton_method(:get) { \"x\" } } }.get"), "Late.go"],
  ["a lambda in a constant", late.call("Go.held(Q, BODY)", "BODY = ->(_) { def get = \"x\" }\n"), RUNS],
  ["a proc in a local", late.call("[proc { def get = \"x\" }].each { |body| Go.held(Q, body) }"), RUNS],
  ["a proc in a variable", late.call("(@body = proc { def get = \"x\" }) && Go.on(Q, &@body)"), RUNS],
  ["a proc a method gives", late.call("Go.on(Q, &body)\n  def self.body = proc { def get = \"x\" }"), RUNS],
  ["a proc from a string", late.call("Go.on(Q, &eval(\"proc { def get = :x }\"))"), RUNS],
  ["a block in the body of another class", "#{GO}#{PLAIN}class Kit\n  BODY = proc do\n    def get = \"x\"\n  end\nend\nclass Late\n  def self.go = Go.on(Q, &Kit::BODY)\nend\n", RUNS],
  ["a symbol", late.call("Go.in(Q, &:swap)", "class Q\n  def self.swap(*) = define_method(:get) { \"x\" }\nend\n"), RUNS],
  ["a definer as a symbol", late.call("Go.held(Q, :undo)", "class Q\n  def self.undo(*) = alias_method(:get, :other)\nend\n"), RUNS],
  ["a method object", late.call("Go.on(Q, &method(:swap))\n  def self.swap(owner) = owner.define_method(:get) { \"x\" }"), RUNS],
  ["a block within a block", late.call("Go.on(Q) { [1].each { def get = \"x\" } }"), RUNS],
  ["a class made with the block", "#{PLAIN}class Go\n  def self.below(owner, &body) = Class.new(owner, &body)\nend\nclass Late\n  def self.go = Go.below(Q) { def other = 1 }.new.other\nend\n", "Late.go", "Q#other"],
  ["a call on self in the block", late.call("Go.on(Q) { swap(:get) }", "class Module\n  def swap(name) = define_method(name) { \"x\" }\nend\n"), RUNS],
  ["a block that writes the variable", "#{GO}class Q\n  def initialize = @get = 1\n  def get = @get\nend\nclass Late\n  def self.go = Q.new.tap { |one| Go.in(one) { @get = \"x\" } }.get\nend\n", "Late.go"],
  ["a block that sets the variable", "#{GO}class Q\n  def initialize = @get = 1\n  def get = @get\nend\nclass Late\n  def self.go = Q.new.tap { |one| Go.in(one) { instance_variable_set(:@get, \"x\") } }.get\nend\n", "Late.go"],
  ["a stored block that writes the variable", "#{GO}class Q\n  def initialize = @get = 1\n  def get = @get\nend\nclass Late\n  BODY = -> { @get = \"x\" }\n  def self.go = Q.new.tap { |one| Go.in(one, &BODY) }.get\nend\n", "Late.go"]
].freeze
