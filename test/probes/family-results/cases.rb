# frozen_string_literal: true

# Methods of one name whose bodies give different types, on classes and
# modules that one object may have. Each type has to hold what any body gives
# that may answer ahead of the one the checker finds.
AB = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\n  def title = 1\nend\n"
MC = "module M\n  def title = \"t\"\n  def label = title\nend\n"
GO = ->(body) { "class Go\n  def go(x)\n    #{body}\n    x\n  end\nend\n" }
CASES = [
  ["a class below, from above", AB, "B.new.label", "::A#label"],
  ["a class below, its own", AB, "B.new.title", "::B#title"],
  ["the class above", AB, "B.new.title", "::A#title"],
  ["two below", "#{AB}class C < A\n  def title = :c\nend\n", "C.new.label", "::A#label"],
  ["below the one below", "#{AB}class C < B\n  def title = :c\n  def own = title\nend\nclass D < B\n  def two = title\nend\nclass E < D\n  def title = nil\nend\n", "E.new.two", "::D#two"],
  ["the one below reads itself", "class A\n  def title = \"t\"\nend\nclass B < A\n  def title = 1\n  def two = title\nend\nclass C < B\n  def title = :c\nend\n", "C.new.two", "::B#two"],
  ["a module, answered by the class", "#{MC}class C\n  include M\n  def title = 1\nend\n", "C.new.label", "::M#label"],
  ["the class over its module", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\n", "C.new.two", "::C#two"],
  ["a module below the class", "#{MC}class A\n  def title = 1\n  def two = title\nend\nclass B < A\n  include M\nend\n", "B.new.two", "::A#two"],
  ["a module prepended", "#{MC}class C\n  prepend M\n  def title = 1\n  def two = title\nend\n", "C.new.two", "::C#two"],
  ["a module prepended below", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\nclass D < C\n  prepend M\nend\n", "D.new.two", "::C#two"],
  ["a module that holds it prepended below", "#{MC}module N\n  include M\nend\nclass C\n  include M\n  def title = 1\n  def two = title\nend\nclass D < C\n  prepend N\nend\n", "D.new.two", "::C#two"],
  ["a module mixed in below first", "#{MC}class C\n  def title = 1\n  def two = title\nend\nclass D < C\n  include M\nend\nclass C\n  include M\nend\n", "D.new.two", "::C#two"],
  ["a module that holds it mixed in below first", "#{MC}module N\n  include M\nend\nclass C\n  def title = 1\n  def two = title\nend\nclass D < C\n  include N\nend\nclass C\n  include M\nend\n", "D.new.two", "::C#two"],
  ["a module in a module, mixed in first", "#{MC}module N\n  def title = 1\n  def two = title\nend\nclass C\n  include N\n  include M\nend\nmodule N\n  include M\nend\n", "C.new.two", "::N#two"],
  ["two modules of one class", "#{MC}module N\n  def title = 1\n  def two = title\nend\nclass C\n  include N\n  include M\nend\n", "C.new.two", "::N#two"],
  ["two modules, the other way", "#{MC}module N\n  def title = 1\n  def two = title\nend\nclass C\n  include M\n  include N\nend\n", "C.new.label", "::M#label"],
  ["a prepended module and one below", "module M\n  def title = :m\nend\nmodule N\n  def title = 1\nend\nclass A\n  prepend M\nend\nclass B < A\n  include N\nend\n", "B.new.title", "::M#title"],
  ["a prepended module and a class below", "module M\n  def title = :m\n  def two = title\nend\nclass A\n  prepend M\nend\nclass B < A\n  def title = 1\nend\n", "B.new.two", "::M#two"],
  ["two prepended modules", "module M\n  def title = :m\nend\nmodule N\n  def title = 1\nend\nclass A\n  prepend M\n  prepend N\nend\n", "A.new.title", "::M#title"],
  ["prepended by name, and one below", "module M\n  def title = :m\nend\nmodule N\n  def title = 1\nend\nclass A\nend\nclass B < A\n  include N\nend\nA.prepend(M)\n", "B.new.title", "::M#title"],
  ["extended on an object", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\n#{GO.("x.extend(M)")}", "Go.new.go(C.new).two", "::C#two"],
  ["prepended on an object's class", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\n#{GO.("x.singleton_class.prepend(M)")}", "Go.new.go(C.new).two", "::C#two"],
  ["prepended by a send", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\n#{GO.("x.class.send(:prepend, M)")}", "Go.new.go(C.new).two", "::C#two"],
  ["prepended by a computed name", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\nclass Go\n  def go(x, n)\n    x.class.send(n, M)\n    x\n  end\nend\n", "Go.new.go(C.new, :prepend).two", "::C#two"],
  ["super from below", "#{AB}class C < A\n  def title = super\n  def two = title\nend\n", "C.new.two", "::C#two"],
  ["super with a module between", "#{MC}class A\n  def title = 1\nend\nclass B < A\n  include M\n  def title = super\n  def two = title\nend\n", "B.new.two", "::B#two"],
  ["super in a module", "class A\n  def title = 1\nend\nmodule M\n  def title = super\n  def two = title\nend\nclass B < A\n  include M\nend\n", "B.new.two", "::M#two"],
  ["super in a module over a module", "module N\n  def title = \"t\"\nend\nmodule M\n  include N\n  def title = super\n  def two = title\nend\nmodule P\n  def title = 1\nend\nclass A\n  include N\nend\nclass B < A\n  include P\n  include M\nend\n", "B.new.two", "::M#two"],
  ["the superclass's method by super_method", "#{AB}class Go\n  def go = B.new.method(:title).super_method.call\nend\n", "Go.new.go", "::Go#go"],
  ["raises above", "class A\n  def title = raise(NotImplementedError)\n  def label = title\nend\nclass B < A\n  def title = 1\nend\nclass C < A\n  def title = nil\nend\n", "C.new.label", "::A#label"],
  ["raises above, rescued", "class A\n  def title\n    raise NotImplementedError\n  rescue NotImplementedError\n    :none\n  end\n  def label = title\nend\nclass B < A\n  def title = 1\nend\n", "A.new.label", "::A#label"],
  ["a raise of the project's own above", "class A\n  def title = raise(\"x\")\n  def label = title\n  def raise(*) = :mine\nend\nclass B < A\n  def title = 1\nend\n", "A.new.label", "::A#label"],
  ["a raise of a class below", "class A\n  def title = raise(\"x\")\n  def label = title\nend\nclass B < A\n  def title = 1\nend\nclass C < A\n  def raise(*) = :mine\nend\n", "C.new.label", "::A#label"],
  ["a loop that ends above", "class A\n  def title = loop { [1].each.tap(&:next).next.then { raise StopIteration } }\n  def label = title\nend\nclass B < A\n  def title = 1\nend\n", "A.new.label", "::A#label"],
  ["class methods", "class A\n  def self.title = \"t\"\n  def self.label = title\nend\nclass B < A\n  def self.title = 1\nend\n", "B.label", "::A.label"],
  ["class methods, its own", "class A\n  def self.title = \"t\"\nend\nclass B < A\n  def self.title = 1\n  def self.two = title\nend\nclass C < B\n  def self.title = nil\nend\n", "C.two", "::B.two"],
  ["a module extended", "module M\n  def title = \"t\"\nend\nclass A\n  extend M\n  def self.title = 1\n  def self.two = title\nend\nclass B < A\n  extend M\nend\n", "B.two", "::A.two"],
  ["an alias above", "class A\n  def one = \"t\"\n  alias title one\n  def label = title\nend\nclass B < A\n  def title = 1\nend\n", "B.new.label", "::A#label"],
  ["an alias of a method answered below", "class A\n  def one = \"t\"\n  alias title one\n  def label = title\nend\nclass B < A\n  def one = 1\n  alias title one\nend\n", "B.new.label", "::A#label"],
  ["an alias below", "#{AB}class C < A\n  def one = :c\n  alias title one\nend\n", "C.new.label", "::A#label"],
  ["a reader below", "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\n  def initialize = @title = 1\n  attr_reader :title\nend\n", "B.new.label", "::A#label"],
  ["a writer that returns its argument", "class A\n  attr_writer :title\n  def put(x) = send(:title=, x)\nend\nclass B < A\n  def title=(x)\n    1\n  end\nend\n", "B.new.put(\"t\")", "::A#put"],
  ["a list the class below changes", "class A\n  def all = [\"t\"]\n  def label = all\nend\nclass B < A\n  def all = [1]\nend\n", "B.new.label", "::A#label"],
  ["a list the two share", "class A\n  def all = [\"t\"].freeze\n  def label = all.first\nend\nclass B < A\n  def all = [1].freeze\nend\n", "B.new.label", "::A#label"],
  ["a test of a result", "class A\n  def title = \"t\"\n  def label = title ? 1 : :never\nend\nclass B < A\n  def title = nil\nend\n", "B.new.label", "::A#label"],
  ["a case on a result", "class A\n  def title = \"t\"\n  def label\n    case title\n    when String then 1\n    end\n  end\nend\nclass B < A\n  def title = :b\nend\n", "B.new.label", "::A#label"],
  ["a class made below", "#{AB}class Go\n  def go = Class.new(A) { def title = :made }.new.label\nend\n", "Go.new.go", "::Go#go"],
  ["a method bound to a class below", "#{AB}class Go\n  def go = A.instance_method(:title).bind_call(B.new)\nend\n", "Go.new.go", "::Go#go"]
].freeze
