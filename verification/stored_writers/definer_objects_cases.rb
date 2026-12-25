# frozen_string_literal: true

# A writer of `@limit` that code outside the class makes by a method object,
# a symbol's proc, or another way to call `attr_writer` that is no plain
# call. In the form of bin/probe.
WAYS = {
  "a method object" => "Box.method(:attr_writer).call(:limit)",
  "a method object, a string" => "Box.method(\"attr_writer\").call(\"limit\")",
  "a method object, by .()" => "Box.method(:attr_writer).(:limit)",
  "a method object, by []" => "Box.method(:attr_writer)[:limit]",
  "a method object, by ===" => "Box.method(:attr_writer) === :limit",
  "a method object in a local" => "make = Box.method(:attr_writer)\nmake.call(:limit)",
  "a public method object" => "Box.public_method(:attr_writer).call(:limit)",
  "a method object, unbound" => "Box.method(:attr_writer).unbind.bind(Box).call(:limit)",
  "an instance method, bind_call" => "Module.instance_method(:attr_writer).bind_call(Box, :limit)",
  "an instance method, bind" => "Module.instance_method(:attr_writer).bind(Box).call(:limit)",
  "a block of it" => "%i[limit].each(&Box.method(:attr_writer))",
  "to_proc" => "Box.method(:attr_accessor).to_proc.call(:limit)",
  "a symbol's proc" => ":attr_writer.to_proc.call(Box, :limit)",
  "a symbol's proc over pairs" => "[[Box, :limit]].each { |one, name| :attr_writer.to_proc.(one, name) }",
  "inject by a symbol" => "[Box, :limit].inject(:attr_writer)",
  "curry" => "Box.method(:attr_writer).curry(1).call(:limit)",
  "composed" => "(Box.method(:attr_writer) << ->(one) { one }).call(:limit)",
  "composed after" => "(->(one) { one } >> Box.method(:attr_writer)).call(:limit)",
  "a symbol composed" => "(:to_sym.to_proc >> Box.method(:attr_writer)).call(\"limit\")",
  "tap" => "Box.tap { |one| one.attr_writer(:limit) }",
  "a list of definers" => "%i[attr_writer].each { |name| Box.method(name).call(:limit) }",
  "a name in a hash" => "Box.method({ a: :attr_writer }[:a]).call(:limit)",
  "a name joined" => "Box.method(\"attr_\" + \"writer\").call(:limit)",
  "singleton_method of the class" => "Box.singleton_class.instance_method(:attr_writer).bind_call(Box, :limit)",
  "attr with true" => "Box.method(:attr).call(:limit, true)",
  "define_method by an object" => "Box.method(:define_method).call(:limit=) { |one| @limit = one }",
  "define_method, a method object of another" => "Box.define_method(:limit=, Other.instance_method(:limit=))",
  "a thread" => "Thread.new { Box.method(:attr_writer).call(:limit) }.join",
  "class_exec" => "Box.class_exec(:limit) { |name| method(:attr_writer).call(name) }",
  "instance_exec" => "Box.instance_exec { method(:attr_writer) }.call(:limit)",
  "an enumerator" => "[:limit].each_entry(&Box.method(:attr_writer))",
  "a pattern" => "Box.method(:attr_writer).then { |make| make.call(:limit) }"
}.freeze
OTHER = "class Shelf\n  def initialize = @limit = 1\n  def limit = @limit\n  attr_writer :limit\nend\nmodule Other\n  def limit=(one)\n    @limit = one\n  end\nend\n"
CASES = WAYS.map do |name, way|
  [name, "class Box\n  def initialize = @limit = 1\n  def limit = @limit\nend\n#{OTHER}class Maker\n  def self.make\n#{way.gsub(/^/, "    ")}\n  end\n  def self.use(box) = box.limit = \"a\"\nend\n",
    "Maker.make; (b = Box.new; Maker.use(b); b.limit)", "Box#limit"]
end + [["right, another method's object", "class Box\n  def initialize = @limit = 1\n  def limit = @limit\nend\nclass Maker\n  def self.make = Box.method(:name).call\nend\n", "Maker.make; Box.new.limit", "Box#limit"]]
