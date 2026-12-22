# frozen_string_literal: true

# More ways to the same: what a made class mixes in, a class below one whose
# superclass is a value, and a block that a call may run on any class.
B0 = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
M1 = "module M\n  def title = 1\nend\n"
CASES = [
 ["a class below a loose one", "#{B0}def pick = A\nclass C < pick\nend\nclass D < C\n  def title = 1\nend\n", "D.new.label", "::A#label"],
 ["a module in a loose class", "#{B0}#{M1}def pick = A\nclass C < pick\n  include M\nend\n", "C.new.label", "::A#label"],
 ["a module in a made class", "#{B0}#{M1}C = Class.new(A) do\n  include M\nend\n", "C.new.label", "::A#label"],
 ["a module in a made class, later", "#{B0}#{M1}C = Class.new(A)\nC.include(M)\n", "C.new.label", "::A#label"],
 ["attr_reader in a made class", "#{B0}C = Class.new(A) do\n  attr_reader :title\nend\n", "C.new.label", "::A#label"],
 ["alias_method in a made class", "#{B0}C = Class.new(A) do\n  def one = 1\n  alias_method :title, :one\nend\n", "C.new.label", "::A#label"],
 ["a string in a made class", "#{B0}C = Class.new(A) do\n  class_eval \"def title = 1\"\nend\n", "C.new.label", "::A#label"],
 ["Class.new by a send", "#{B0}C = Class.send(:new, A) do\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["Class.new by an alias constant", "#{B0}K = Class\nC = K.new(A) do\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["Class.new with a block passed", "#{B0}BODY = proc { def title = 1 }\nC = Class.new(A, &BODY)\n", "C.new.label", "::A#label"],
 ["Class.new with class_exec inside", "#{B0}C = Class.new(A) do\n  class_exec do\n    def title = 1\n  end\nend\n", "C.new.label", "::A#label"],
 ["Class.new inherited by class", "#{B0}class C < Class.new(A)\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a ternary parent", "#{B0}class C < (true ? A : Object)\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a const_get parent", "#{B0}class C < Object.const_get(:A)\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a const_set parent", "#{B0}Object.const_set(:P, A)\nclass C < P\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a dup", "#{B0}C = A.dup\nclass C\n  def title = 1\nend\n", "C.new.label", "::A#label"],
 ["a def in a def of a module", "#{B0}module N\n  def go\n    def title = 1\n    self\n  end\nend\nclass B\n  include N\nend\n", "B.new.go.label", "::A#label"],
 ["prepend in the body", "#{B0}#{M1}class B\n  prepend M\nend\n", "B.new.label", "::A#label"],
 ["extend in the body", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nclass B < A\nend\n#{M1}class B\n  extend M\nend\n", "B.label", "::A.label"],
 ["a module of a module", "#{B0}#{M1}module N\n  include M\nend\nclass B\n  include N\nend\n", "B.new.label", "::A#label"],
 ["a module's own sibling", "module M1\n  def title = \"t\"\n  def label = title\nend\nmodule M2\n  def title = 1\nend\nclass C\n  include M1\n  include M2\nend\n", "C.new.label", "::M1#label"],
 ["a sibling on one object", "module M1\n  def title = \"t\"\n  def label = title\nend\nmodule M2\n  def title = 1\nend\nclass C\n  def self.make = new.extend(M1).extend(M2)\nend\n", "C.make.label", "::M1#label"],
 ["a refinement", "#{B0}module R\n  refine B do\n    def title = 1\n  end\nend\nusing R\nclass Go\n  def self.go = B.new.title\nend\n", "Go.go", "::Go.go"],
 ["a reader through the subclass", "#{B0}class Go\n  def self.go = B.new.title\nend\nB.class_eval do\n  def title = 1\nend\n", "Go.go", "::Go.go"],
 ["inherited hook", "class A\n  def title = \"t\"\n  def label = title\n  def self.inherited(k)\n    super\n    k.class_eval { def title = 1 }\n  end\nend\nclass B < A\nend\n", "B.new.label", "::A#label"],
 ["DelegateClass", "require \"delegate\"\n#{B0}class C < DelegateClass(A)\n  def title = 1\nend\n", "C.new(A.new).title; A.new.label", "::A#label"],
 ["the same type below", "#{B0}B.class_eval do\n  def title = \"u\"\nend\n", "B.new.label", "::A#label"],
]
