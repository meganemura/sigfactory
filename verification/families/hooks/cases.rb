# frozen_string_literal: true
# Other ways to put a body ahead of A#title, or above a `super`, at head 19d013224.
base = "class A\n  def title = 1\nend\n"
mod = "module M\n  def title = :m\nend\n"
two = "class B < A\n  def two = 2\nend\n"
a = "A#title"
fam = {
  "control family" => ["#{base}class B < A\n  def title = \"b\"\nend\n", "A.new.title", a],
  "include in a loop" => ["#{mod}#{base}class B < A\n  [M].each { |m| include m }\nend\n", "B.new.title", a],
  "include of a splat" => ["#{mod}#{base}class B < A\n  MODS = [M].freeze\n  include(*MODS)\nend\n", "B.new.title", a],
  "send(:include)" => ["#{mod}#{base}class B < A\n  send(:include, M)\nend\n", "B.new.title", a],
  "include from the inherited hook" => ["#{mod}class A\n  def title = 1\n  def self.inherited(low)\n    super\n    low.include(M)\n  end\nend\n#{two}", "B.new.title", a],
  "include from the included hook of another module" => ["#{mod}module N\n  def self.included(base) = base.include(M)\nend\n#{base}class B < A\n  include N\nend\n", "B.new.title", a],
  "include from extended" => ["#{mod}module N\n  def self.extended(base) = base.extend(M)\nend\n#{base}class Q\n  def go = A.new.extend(N).title\nend\n", "Q.new.go", a],
  "singleton include" => ["#{mod}#{base}class Q\n  def go(o = A.new) = o.tap { |x| x.singleton_class.include(M) }.title\nend\n", "Q.new.go", a],
  "singleton prepend by a value" => ["#{mod}#{base}class Q\n  def go(o = A.new, m = M) = o.singleton_class.prepend(m) && o.title\nend\n", "Q.new.go", a],
  "Class.new in a def" => ["#{base}class Q\n  def go = Class.new(A) { def title = :q }.new.title\nend\n", "Q.new.go", a],
  "Class.new with include" => ["#{mod}#{base}class Q\n  def go = Class.new(A) { include M }.new.title\nend\n", "Q.new.go", a],
  "Class.new then include" => ["#{mod}#{base}class Q\n  def go = Class.new(A).include(M).new.title\nend\n", "Q.new.go", a],
  "Class.new of a variable" => ["#{mod}#{base}class Q\n  def go(k = A) = Class.new(k) { include M }.new.title\nend\n", "Q.new.go", a],
  "clone of the class" => ["#{mod}#{base}class Q\n  def go = A.clone.prepend(M).new.title\nend\n", "Q.new.go", a],
  "DelegateClass" => ["require \"delegate\"\n#{base}class D < DelegateClass(A)\n  def title = :d\nend\n", "D.new(A.new).title", "A#title"],
  "a module that a class below has through two steps" => ["#{mod}module N\n  include M\nend\n#{base}class B < A\n  include N\nend\n", "B.new.title", a],
  "a module that gets another later" => ["module M\nend\nmodule N\n  def title = :n\nend\n#{base}class B < A\n  include M\nend\nM.include(N)\n", "B.new.title", a],
  "a module that gets a def later" => ["module M\nend\n#{base}class B < A\n  include M\nend\nM.define_method(:title) { :late }\n", "B.new.title", a],
  "a module that gets a def by module_eval" => ["module M\nend\n#{base}class B < A\n  include M\nend\nM.module_eval \"def title = :late\"\n", "B.new.title", a],
  "alias below" => ["#{base}class B < A\n  def name2 = :x\n  alias title name2\nend\n", "B.new.title", a],
  "alias_method below" => ["#{base}class B < A\n  def name2 = :x\n  alias_method :title, :name2\nend\n", "B.new.title", a],
  "attr below" => ["#{base}class B < A\n  attr_accessor :title\nend\n", "B.new.title", a],
  "Struct below" => ["#{base}module T\n  def title = 3\nend\nS = Struct.new(:title) { include T }\n", "S.new(:s).title", "T#title"],
  "Data below a module" => ["module T\n  def title = 3\nend\nS = Data.define(:title) { include T }\n", "S.new(title: :s).title", "T#title"],
  "delegate below" => ["require \"forwardable\"\n#{base}class B < A\n  extend Forwardable\n  def_delegator :box, :first, :title\n  def box = [:x]\nend\n", "B.new.title", a],
  "refine and super" => ["class A\n  def title = 1\n  def go = title\nend\nclass B < A\n  protected def title = :b\nend\n", "B.new.go", "A#go"],
  "a singleton family" => ["class A\n  def self.title = 1\nend\nclass B < A\n  class << self\n    def title = :b\n  end\nend\nclass Q\n  def go(k = B) = k.title\nend\n", "Q.new.go", "A.title"],
  "extend ahead of a singleton of the parent" => ["#{mod}class A\n  def self.title = 1\nend\nclass B < A\n  extend M\nend\n", "B.title", "A.title"],
  "extend in begin" => ["#{mod}class A\n  def self.title = 1\nend\nclass B < A\n  begin\n    extend M\n  end\nend\n", "B.title", "A.title"],
  "instance_eval extend" => ["#{mod}class A\n  def self.title = 1\nend\nclass B < A\nend\nB.instance_eval { extend M }\n", "B.title", "A.title"],
  "a raise with ensure return" => ["class A\n  def title\n    raise \"no\"\n  ensure\n    return :e\n  end\nend\nclass B < A\n  def title = 1\nend\n", "A.new.title", a],
  "a raise of the app's own" => ["class A\n  def title = raise(\"no\")\n  def raise(*) = :own\nend\nclass B < A\n  def title = 1\nend\n", "A.new.title", a],
  "a raise replaced below" => ["class A\n  def title = raise(\"no\")\nend\nclass C < A\n  def raise(*) = :own\nend\nclass B < A\n  def title = 1\nend\n", "C.new.title", a],
  "a raise by method_missing name" => ["class A\n  def title = raise(NotImplementedError)\nend\nclass B < A\n  def title = 1\nend\nclass C < A\n  define_method(:raise) { |*| :own }\nend\n", "C.new.title", a],
  "raise rescued below" => ["class A\n  def title = raise(\"no\")\nend\nclass B < A\n  def title = 1\nend\nclass C < A\n  def title = (super rescue :c)\nend\n", "C.new.title", a],
}
sup = {
  "to_s above by class_eval" => ["class A\nend\nA.class_eval { def to_s = :a }\nclass B < A\n  def to_s = super\nend\n", "B.new.to_s", "B#to_s"],
  "to_s above by a hook" => ["module L\n  def to_s = :l\nend\nclass A\n  def self.inherited(k) = k.include(L)\nend\nclass B < A\n  def to_s = super\nend\n", "B.new.to_s", "B#to_s"],
  "to_s above by Object include" => ["module L\n  def hash = :l\nend\nObject.include(L)\nclass B\n  def hash = super\nend\n", "B.new.hash", "B#hash"],
  "inspect by super with a prepend above" => ["module L\n  def inspect = :l\nend\nclass A\nend\nA.prepend(L)\nclass B < A\n  def inspect = super\nend\n", "B.new.inspect", "B#inspect"],
  "to_s in Struct with a member of the name" => ["S = Struct.new(:hash) do\n  def hash = super\nend\n", "S.new(:h).hash", "S#hash"],
  "to_s of a String below" => ["class T < String\n  def to_s = super\n  def upcase = super\nend\n", "T.new(\"a\").upcase", "T#upcase"],
  "dup by super" => ["class A\n  def dup = :a\nend\nclass B < A\n  def dup = super\nend\n", "B.new.dup", "B#dup"],
  "first in a list" => ["class L < Array\n  def first(*) = super\nend\n", "L.new([1, 2]).first(1)", "L#first"],
  "each in a list" => ["class L < Array\n  def each = super\nend\n", "L.new([1]).each", "L#each"],
  "fetch in a hash" => ["class H < Hash\n  def fetch(k) = super\nend\n", "H.new.merge!(a: 1).fetch(:a)", "H#fetch"],
  "message in an error" => ["class E < StandardError\n  def message = super\nend\n", "E.new(:sym).message", "E#message"],
  "message from a to_s below" => ["class E < StandardError\n  def message = super\nend\nclass F < E\n  def to_s = :f\nend\n", "F.new.message", "E#message"],
  "respond_to_missing" => ["class R\n  def respond_to?(n, all = false) = super\n  def respond_to_missing?(*) = 7\nend\n", "R.new.respond_to?(:zz)", "R#respond_to?"],
  "eql by super" => ["class R\n  def ==(o) = super\nend\nclass U < R\n  include Comparable\n  def <=>(o) = 0\nend\n", "(U.new == 1)", "R#=="],
  "coerce of a number" => ["class N < Numeric\n  def coerce(o) = [N.new, self]\n  def +(o) = :sum\nend\nclass Q\n  def go = 1 + N.new\nend\n", "Q.new.go", "Q#go"],
  "to_str of an object" => ["class P\n  def to_str = \"p\"\n  def ==(o) = :same\nend\nclass Q\n  def go = \"p\" == P.new\nend\n", "Q.new.go", "Q#go"],
  "sort by the app's spaceship" => ["class P\n  include Comparable\n  def <=>(o) = nil\nend\nclass Q\n  def go = P.new.clamp(P.new, P.new) rescue :r\nend\n", "Q.new.go", "Q#go"],
  "to_proc of an object" => ["class P\n  def to_proc = ->(x) { :p }\nend\nclass Q\n  def go = [1].map(&P.new).first\nend\n", "Q.new.go", "Q#go"],
}
blk = {
  "a loop opens the class" => ["[1, :two].each do |x|\n  class T\n    def one = 1\n  end\n  T.define_method(:one) { x }\nend\n", "T.new.one", "T#one"],
  "a block opens it, a hook edits" => ["class Object\n  def self.inherited(k)\n    super\n    k.define_method(:one) { :hook } if k.name == \"T\"\n  end\nend\nBox = Struct.new(:a) do\n  class T\n  end\n  class T\n    def two = 2\n  end\nend\n", "Box; T.new.one", "T#two"],
  "Data block holds a class" => ["D = Data.define(:a) do\n  class Inner\n    def one = 1\n  end\nend\nInner.class_eval { def one = :x }\n", "Inner.new.one", "Inner#one"],
}
CASES = [fam, sup, blk].flat_map { |set| set.map { |n, (s, x, t)| [n, s, x, t] } }.freeze
