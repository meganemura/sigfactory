# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A method that every object has writes an instance variable of a class that knows nothing of it.
Q = "class Q\n  def initialize = @a = 1\n  def get = @a\nend\n"
CASES = {
  "Object" => "class Object\n  def shift(v) = @a = v\nend\n",
  "Object, spelled from the root" => "module M\n  class ::Object\n    def shift(v) = @a = v\n  end\nend\n",
  "BasicObject" => "class BasicObject\n  def shift(v) = @a = v\nend\n",
  "Kernel" => "module Kernel\n  def shift(v) = @a = v\nend\n",
  "the top" => "def shift(v) = @a = v\n",
  "the top, under a condition" => "if RUBY_VERSION\n  def shift(v) = @a = v\nend\n",
  "Object, an attribute writer" => "class Object\n  attr_writer :a\n  def shift(v) = self.a = v\nend\n",
  "Object, an attribute writer made from outside" => "Object.attr_writer :a\ndef shift(v) = self.a = v\n",
  "Object, a memo" => "class Object\n  def shift(v)\n    @a = nil\n    @a ||= v\n  end\nend\n",
  "Object, several at once" => "class Object\n  def shift(v)\n    @a, @b = v, v\n  end\nend\n",
  "Object, in a block" => "class Object\n  def shift(v) = [v].each { |w| @a = w }\nend\n",
  "Object, define_method" => "class Object\n  define_method(:shift) { |v| @a = v }\nend\n",
  "Object, define_method from outside" => "Object.define_method(:shift) { |v| @a = v }\n",
  "Object, class_eval" => "Object.class_eval do\n  def shift(v) = @a = v\nend\n",
  "Object, instance_variable_set" => "class Object\n  def shift(v) = instance_variable_set(:@a, v)\nend\n",
  "a module in Object" => "module S\n  def shift(v) = @a = v\nend\nclass Object\n  include S\nend\n",
  "a module prepended to Object" => "module S\n  def shift(v) = @a = v\nend\nclass Object\n  prepend S\nend\n",
  "a module in a module in Object" => "module S\n  def shift(v) = @a = v\nend\nmodule T\n  include S\nend\nclass Object\n  include T\nend\n",
  "a module at the top" => "module S\n  def shift(v) = @a = v\nend\ninclude S\n",
  "a module handed to Object" => "module S\n  def shift(v) = @a = v\nend\nObject.include S\n",
  "a module sent to Object" => "module S\n  def shift(v) = @a = v\nend\nObject.send(:include, S)\n",
  "a module in Kernel" => "module S\n  def shift(v) = @a = v\nend\nmodule Kernel\n  include S\nend\nclass Object\n  include Kernel\nend\n",
  "a module with a writer in Object" => "module S\n  attr_writer :a\n  def shift(v) = self.a = v\nend\nclass Object\n  include S\nend\n",
  "Object under another name" => "Root = Object\nclass Root\n  def shift(v) = @a = v\nend\n"
}.map { |name, code| [name, "#{Q}#{code}", "q = Q.new; q.send(:shift, 'x'); q.get", "Q#get"] } + [
  ["the program's own object", "#{Q}@a = \"x\"\n", "Q.new.get", "Q#get"],
  ["a class of its own", "#{Q}class R\n  def shift(v) = @a = v\nend\n", "Q.new.get", "Q#get"],
  ["another variable", "#{Q}class Object\n  def shift(v) = @other = v\nend\n", "q = Q.new; q.shift('x'); q.get", "Q#get"]
]
