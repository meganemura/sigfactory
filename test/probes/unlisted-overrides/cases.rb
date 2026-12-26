# frozen_string_literal: true

# A class below another answers a method with a body that no class statement
# shows: a class_eval, a def on the class itself, a def in a def, a class made
# by Class.new, or one whose superclass is a value. A#label reads A#title, so
# its type has to hold there too. The rows named "control" keep their type.
B0 = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
M1 = "module M\n  def title = 1\nend\n"
GO = lambda { |body| "class Go\n  def self.go(x)\n    #{body}\n    x\n  end\nend\n" }
CASES = [
 ["class_eval block multi-line", "#{B0}B.class_eval do\n  def title = 1\nend\n", "B.new.label", "::A#label"],
 ["class_exec block", "#{B0}B.class_exec do\n  def title = 1\nend\n", "B.new.label", "::A#label"],
 ["class_eval in def", "#{B0}class Go\n  def self.go\n    B.class_eval do\n      def title = 1\n    end\n  end\nend\n", "Go.go; B.new.label", "::A#label"],
 ["Class.new block", "#{B0}class Go\n  def self.go = Class.new(A) do\n    def title = 1\n  end\nend\n", "Go.go.new.label", "::A#label"],
 ["send class_eval", "#{B0}B.send(:class_eval) do\n  def title = 1\nend\n", "B.new.label", "::A#label"],
 ["include on a constant", "#{B0}#{M1}B.include(M)\n", "B.new.label", "::A#label"],
 ["include in the body", "#{B0}#{M1}class B\n  include M\nend\n", "B.new.label", "::A#label"],
 ["prepend later", "#{B0}#{M1}#{GO.("x.prepend(M)")}", "Go.go(B); B.new.label", "::A#label"],
 ["extend an object", "#{B0}#{M1}#{GO.("x.extend(M)")}", "Go.go(A.new).label", "::A#label"],
 ["attr_reader in a class_eval", "#{B0}B.class_eval do\n  attr_reader :title\nend\n", "B.new.label", "::A#label"],
 ["attr_reader in the body", "#{B0}class B\n  attr_reader :title\nend\n", "B.new.label", "::A#label"],
 ["define_method in the body", "#{B0}class B\n  define_method(:title) { 1 }\nend\n", "B.new.label", "::A#label"],
 ["define_method on a constant", "#{B0}B.define_method(:title) { 1 }\n", "B.new.label", "::A#label"],
 ["alias in the body", "#{B0}class B\n  def one = 1\n  alias title one\nend\n", "B.new.label", "::A#label"],
 ["alias_method on a constant", "#{B0}class B\n  def one = 1\nend\nB.alias_method(:title, :one)\n", "B.new.label", "::A#label"],
 ["a def in an if of the body", "#{B0}class B\n  if true\n    def title = 1\n  end\nend\n", "B.new.label", "::A#label"],
 ["a def in a def", "#{B0}class B\n  def go\n    def title = 1\n    self\n  end\nend\n", "B.new.go.label", "::A#label"],
 ["a class made from the parent, named", "#{B0}C = Class.new(A) do\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a class made from the child", "#{B0}C = Class.new(B) do\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a class made from a parameter", "#{B0}class Go\n  def self.go(k) = Class.new(k) { def title = 1 }\nend\n", "Go.go(A).new.label", "::A#label"],
 ["a class made and reopened by name", "#{B0}C = Class.new(A)\nclass C\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a class made and evaluated", "#{B0}C = Class.new(A)\nC.class_eval do\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a class made with define_method", "#{B0}C = Class.new(A) { define_method(:title) { 1 } }\n", "C.new.label", "::A#label"],
 ["a class made from the parent in a local", "#{B0}class Go\n  def self.go\n    c = Class.new(A)\n    c.class_eval { def title = 1 }\n    c\n  end\nend\n", "Go.go.new.label", "::A#label"],
 ["a parent by a value", "#{B0}P = A\nclass C < P\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a parent by a call", "#{B0}def pick = A\nclass C < pick\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a Struct with the parent", "#{B0}class C < Struct.new(:a)\n  def title = 1\nend\n", "C.new(1).title; A.new.label", "::A#label"],
 ["a singleton method of a subclass", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nclass B < A\nend\nB.singleton_class.class_eval do\n  def title = 1\nend\n", "B.label", "::A.label"],
 ["a def on the subclass", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nclass B < A\nend\ndef B.title = 1\n", "B.label", "::A.label"],
 ["class << the subclass", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nclass B < A\nend\nclass << B\n  def title = 1\nend\n", "B.label", "::A.label"],
 ["a def in a made class's singleton", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nC = Class.new(A) do\n  def self.title = 1\nend\n", "C.label", "::A.label"],
 ["a module's method answered by the includer", "module M\n  def title = \"t\"\n  def label = title\nend\nclass B\n  include M\nend\nB.class_eval do\n  def title = 1\nend\n", "B.new.label", "::M#label"],
 ["control: an unrelated class", "#{B0}class D\nend\nD.class_eval do\n  def title = 1\nend\n", "A.new.label", "::A#label"],
 ["control: a class made from nothing", "#{B0}D = Class.new do\n  def title = 1\nend\n", "A.new.label", "::A#label"],
 ["control: a class made from another", "#{B0}D = Class.new(StandardError) do\n  def title = 1\nend\n", "A.new.label", "::A#label"],
]
