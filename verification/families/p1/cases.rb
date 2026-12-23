# A module that a class prepends, and a body that answers ahead of it or in place of it.
M = "module M\n  def title = \"t\"\n  def label = title\nend\n"
A = "#{M}class A\n  prepend M\n  def title = 1\n  def two = title\nend\n"
CASES = [
  ["prepend, control", A, "A.new.label", "::M#label"], ["prepend, control two", A, "A.new.two", "::A#two"],
  ["prepend, a class includes it under if", "#{A}class C\n  include M if true\n  def title = :c\nend\n", "C.new.label", "::M#label"],
  ["prepend, the class below prepends another", "#{A}module N\n  def title = :n\nend\nclass B < A\n  prepend N\nend\n", "B.new.label", "::M#label"],
  ["prepend, below by a condition", "#{A}module N\n  def title = :n\nend\nclass B < A\n  prepend N if true\nend\n", "B.new.label", "::M#label"],
  ["prepend, twice in the class", "#{M}module N\n  def title = :n\nend\nclass A\n  prepend M\n  prepend N\n  def title = 1\nend\n", "A.new.label", "::M#label"],
  ["prepend, twice in one call", "#{M}module N\n  def title = :n\nend\nclass A\n  prepend N, M\n  def title = 1\nend\n", "A.new.label", "::M#label"],
  ["prepend, one call the other way", "#{M}module N\n  def title = :n\nend\nclass A\n  prepend M, N\n  def title = 1\nend\n", "A.new.label", "::M#label"],
  ["prepend, super reaches the class", "module M\n  def title = super\nend\nclass A\n  prepend M\n  def title = 1\nend\n", "A.new.title", "::M#title"],
  ["prepend, two hosts", "#{A}class Z\n  prepend M\n  def title = :z\nend\n", "Z.new.label", "::M#label"],
  ["prepend, extended by one object", "#{A}class Go\n  def go = Object.new.extend(M).tap { |o| def o.title = :o }\nend\n", "Go.new.go.label", "::M#label"],
  ["prepend, two by a class that undefines", "#{A}module M\n  private def nope = 1\nend\nclass Go\n  def go = M.send(:remove_method, :title)\nend\n", "Go.new.go; A.new.two", "::A#two"],
  ["prepend, module of the module", "module K\n  def title = \"k\"\n  def label = title\nend\nmodule M\n  include K\nend\nclass A\n  prepend M\n  def title = 1\nend\nclass D\n  include K\n  def title = :d\nend\n", "D.new.label", "::K#label"],
  ["prepend, module of the module, on A", "module K\n  def title = \"k\"\n  def label = title\nend\nmodule M\n  include K\nend\nclass A\n  prepend M\n  def title = 1\nend\n", "A.new.label", "::K#label"],
  ["prepend, nested name", "module X\n  module M\n    def title = \"t\"\n    def label = title\n  end\n  class A\n    prepend M\n    def title = 1\n  end\nend\nmodule M\n  def title = 5\nend\nclass Q < X::A\n  include ::M\n  def title = :q\nend\n", "Q.new.label", "::X::M#label"],
].freeze
