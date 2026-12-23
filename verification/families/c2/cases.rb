MC = "module M\n  def title = \"t\"\n  def label = title\nend\n"
C1 = "class C\n  include M\n  def title = 1\n  def two = title\nend\n"
C0 = "class C\n  def title = 1\n  def two = title\nend\n"
CM = "class C\n  include M\nend\n"
G = ->(b) { "class Go\n  def go\n    #{b}\n  end\nend\n" }
A1 = "class A\n  def title = \"t\"\n  def label = title\nend\n"
CASES = [
  ["ctl class over module", "#{MC}#{C1}class D < C\nend\n", "D.new.two", "::C#two"],
  # C: a subclass mixes M in first, by other spellings
  ["below first, D.include(M)", "#{MC}#{C0}class D < C\nend\nD.include(M)\n#{CM}", "D.new.two", "::C#two"],
  ["below first, send", "#{MC}#{C0}class D < C\nend\nD.send(:include, M)\n#{CM}", "D.new.two", "::C#two"],
  ["below first, inherited hook", "#{MC}class C\n  def self.inherited(sub)\n    super\n    sub.include(M)\n  end\n  def title = 1\n  def two = title\nend\nclass D < C\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, inherited hook send", "#{MC}class C\n  def self.inherited(sub)\n    super\n    sub.send(:include, M)\n  end\n  def title = 1\n  def two = title\nend\nclass D < C\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, renamed module", "#{MC}Named = M\n#{C0}class D < C\n  include Named\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, splat list", "#{MC}MODS = [M].freeze\n#{C0}class D < C\n  include(*MODS)\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, each", "#{MC}#{C0}class D < C\n  [M].each { |m| include m }\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, Class.new", "#{MC}#{C0}D = Class.new(C) { include M }\n#{CM}", "D.new.two", "::C#two"],
  ["below first, local class", "#{MC}#{C0}class D < C\nend\nd = D\nd.include(M)\n#{CM}", "D.new.two", "::C#two"],
  ["below first, included hook of another", "#{MC}module N\n  def self.included(base)\n    base.include(M)\n  end\nend\n#{C0}class D < C\n  include N\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, class method that includes", "#{MC}class C\n  def self.labelled = include(M)\n  def title = 1\n  def two = title\nend\nclass D < C\n  labelled\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, singleton class statement", "#{MC}#{C0}class Go\n  def go\n    x = C.new\n    class << x\n      include M\n    end\n    C.include(M)\n    x\n  end\nend\n#{CM}", "C.new.two", "::C#two"],
  ["object extended first, C includes later", "#{MC}#{C0}OLD = C.new.extend(M)\n#{CM}", "OLD.two", "::C#two"],
  ["below first by a renamed holder", "#{MC}module N\n  include M\nend\nNamed = N\n#{C0}class D < C\n  include Named\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first by a class_eval", "#{MC}#{C0}class D < C\nend\nD.class_eval { include M }\n#{CM}", "D.new.two", "::C#two"],
  ["below first by a class_eval string", "#{MC}#{C0}class D < C\nend\nD.class_eval(\"include M\")\n#{CM}", "D.new.two", "::C#two"],
  ["below first in class with a condition", "#{MC}#{C0}class D < C\n  include M if true\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, nested namespace", "module Shop\n#{MC}#{C0}  class D < C\n    include Shop::M\n  end\n#{CM}end\n", "Shop::D.new.two", "::Shop::C#two"],
  ["prepend called on the subclass", "#{MC}#{C1}class D < C\nend\nD.prepend(M)\n", "D.new.two", "::C#two"],
  ["prepend of a renamed module", "#{MC}#{C1}Named = M\nclass D < C\n  prepend Named\nend\n", "D.new.two", "::C#two"],
  ["prepend by a hook", "#{MC}class C\n  include M\n  def self.inherited(sub)\n    super\n    sub.prepend(M)\n  end\n  def title = 1\n  def two = title\nend\nclass D < C\nend\n", "D.new.two", "::C#two"],
  ["prepend of a splat", "#{MC}MODS = [M].freeze\n#{C1}class D < C\n  prepend(*MODS)\nend\n", "D.new.two", "::C#two"],
  ["module changed after: K into M", "module K\n  def title = \"t\"\nend\nmodule M\n  def title = 1\n  def two = title\nend\nclass C\n  include M\nend\nC.include(K)\nmodule M\n  include K\nend\n", "C.new.two", "::M#two"],
  ["module changed after: hook", "module K\n  def title = \"t\"\nend\nmodule M\n  def title = 1\n  def two = title\n  def self.included(base)\n    base.include(K)\n  end\nend\nclass C\n  include M\nend\nmodule M\n  include K\nend\n", "C.new.two", "::M#two"],
  ["refinement", "#{A1}module Fine\n  refine A do\n    def title = 1\n  end\nend\nusing Fine\n#{G.("A.new.title")}", "Go.new.go", "::Go#go"],
  ["extend self, a singleton over it", "module M\n  extend self\n  def title = \"t\"\n  def label = title\n  def self.title = 1\nend\n", "M.label", "::M#label"],
  ["extended module, the class's own", "#{MC}class A\n  extend M\n  def self.title = 1\nend\n", "A.label", "::M#label"],
  ["module_function answered by a class", "module M\n  module_function\n  def title = \"t\"\n  def label = title\nend\nclass C\n  include M\n  def title = 1\n  def two = label\nend\n", "C.new.two", "::C#two"],
  ["extended module, define_singleton_method", "#{MC}class A\n  extend M\nend\nA.define_singleton_method(:title) { 1 }\n", "A.label", "::M#label"],
  ["module over a struct member", "#{MC}Row = Struct.new(:title) do\n  include M\nend\n", "Row.new(1).label", "::M#label"],
  ["module over a data member", "#{MC}class Row < Data.define(:title)\n  include M\nend\n", "Row.new(1).label", "::M#label"],
  ["module over a data block def", "#{MC}Row = Data.define(:x) do\n  include M\n  def title = 1\nend\n", "Row.new(1).label", "::M#label"],
  ["super_method send", "#{A1}class B < A\n  def title = 1\n  def two = method(:title).super_method.call\nend\n", "B.new.two", "::B#two"]
].freeze
