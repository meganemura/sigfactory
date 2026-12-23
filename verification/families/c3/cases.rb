G = ->(b) { "class Go\n  def go\n    #{b}\n  end\nend\n" }
A1 = "class A\n  def title = \"t\"\n  def label = title\nend\n"
BASE = "class Base\n  def title = :base\nend\n"
LATER = "[].each do\n  class Box\n    def title = \"t\"\n  end\nend\n"
MC = "module M\n  def title = \"t\"\n  def label = title\nend\n"
CM = "class C\n  include M\nend\n"
C0 = "class C\n  def title = 1\n  def two = title\nend\n"
CASES = [
  ["ctl class in a block", "[1].each do\n  class Box\n    def title = \"t\"\n  end\nend\n", "Box.new.title", "::Box#title"],
  ["never run, eval of a write", "#{BASE}eval(\"Box = Class.new(Base)\")\n#{LATER}#{G.("Box.new.title")}", "Go.new.go", "::Go#go"],
  ["never run, const_set by a string send", "#{BASE}Object.public_send(\"const_set\", \"Box\", Class.new(Base))\n#{LATER}#{G.("Box.new.title")}", "Go.new.go", "::Go#go"],
  ["never run, a loaded library with no signature", "class Go\n  def go = DidYouMean::SpellChecker.new(dictionary: %w[a]).correct(\"a\")\nend\n[].each do\n  class DidYouMean::SpellChecker\n    def correct(word) = 1\n  end\nend\n", "Go.new.go", "::Go#go"],
  ["never run, a library in a module statement", "class Go\n  def go = DidYouMean::Jaro.distance(\"a\", \"a\")\nend\n[].each do\n  module DidYouMean\n    module Jaro\n      def self.distance(a, b) = :mine\n    end\n  end\nend\n", "Go.new.go", "::Go#go"],
  ["never run, required library with no signature", "require \"irb\"\n[].each do\n  class IRB::Color\n    def self.clear(*) = 1\n  end\nend\n#{G.("IRB::Color.clear")}", "Go.new.go", "::Go#go"],
  ["a def in a condition in a class of a block", "#{BASE}[1].each do\n  class Box < Base\n    def title = \"t\" if defined?(Nope)\n  end\nend\n", "Box.new.title", "::Box#title"],
  ["a def after a condition in the block", "#{BASE}[1].each do\n  class Box < Base\n    unless method_defined?(:title)\n      def title = \"t\"\n    end\n  end\nend\n", "Box.new.title", "::Box#title"],
  ["a break before the def", "#{BASE}[1].each do\n  class Box < Base\n    BOX = new.title\n    def title = \"t\"\n  end\nend\n", "Box::BOX", "::Box#title"],
  ["a method in a block and removed", "#{BASE}[1].each do\n  class Box < Base\n    def title = \"t\"\n    undef_method :title\n    def two = title\n  end\nend\nclass Box2 < Box\nend\n", "Box2.new.two", "::Box#two"],
  ["a class in a block, answered below", "[1].each do\n  class Box\n    def title = \"t\"\n    def label = title\n  end\n  class Lid < Box\n    def title = 1\n  end\nend\n", "Lid.new.label", "::Box#label"],
  ["a class in a block below a plain one", "#{A1}[1].each do\n  class B < A\n    def title = 1\n  end\nend\n", "B.new.label", "::A#label"],
  ["a module in a block, answered by the class", "[1].each do\n  module M\n    def title = \"t\"\n    def label = title\n  end\n  class C\n    include M\n    def title = 1\n  end\nend\n", "C.new.label", "::M#label"],
  ["a data class with super", "Point = Data.define(:x) do\n  def x = super\nend\n", "Point.new(1).x", "::Point#x"],
  ["a struct class, super of hash member", "Point = Struct.new(:hash) do\n  def hash = super\nend\n", "Point.new(\"h\").hash", "::Point#hash"],
  ["a struct class, super of to_s member", "Point = Struct.new(:to_s) do\n  def label = to_s\nend\n", "Point.new(1).label", "::Point#label"],
  ["a struct class, super of size", "Point = Struct.new(:size) do\n  def label = size\nend\n", "Point.new(\"s\").label", "::Point#label"],
  ["a data class, to_h replaced", "Point = Data.define(:x) do\n  def to_h = 1\n  def label = to_h\nend\n", "Point.new(1).label", "::Point#label"],
  ["a struct class in a rescue", "class Base2\n  def title = 1\nend\nbegin\n  Point = Struct.new(:x, keyword_init: Nope) do\n    def title = \"t\"\n  end\nrescue NameError\n  Object.const_set(:Point, Base2)\nend\n#{G.("Point.new.title")}", "Go.new.go", "::Go#go"],
  ["a struct class's condition def", "Point = Struct.new(:title) do\n  def title = \"t\" if defined?(Nope)\nend\n", "Point.new(1).title", "::Point#title"],
  ["a struct class breaks", "Point = Struct.new(:x) do\n  next if true\n  def x = \"t\"\nend\n", "Point.new(1).x", "::Point#x"],
  ["a data block that includes", "module M\n  def title = :m\n  def label = title\nend\nPoint = Data.define(:title) do\n  include M\nend\n", "Point.new(1).label", "::M#label"],
  # C: an include under any statement
  ["below first, an include in unless", "#{MC}#{C0}class D < C\n  unless self == Integer\n    include M\n  end\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, an include in begin", "#{MC}#{C0}class D < C\n  begin\n    include M\n  rescue NameError\n    nil\n  end\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, self.include", "#{MC}#{C0}class D < C\n  self.include M\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, a chained include", "#{MC}#{C0}class D < C\n  x = include(M)\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, include in and", "#{MC}#{C0}class D < C\n  defined?(M) && include(M)\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, a class path", "#{MC}#{C0}class D < C\nend\nclass Object::D\n  include M\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, a class in a block", "#{MC}#{C0}[1].each do\n  class D < C\n    include M\n  end\nend\n#{CM}", "D.new.two", "::C#two"],
  ["below first, class << self holds", "#{MC}#{C0}class D < C\n  class << self\n    D.include M\n  end\nend\n#{CM}", "D.new.two", "::C#two"],
  ["a prepend in a condition", "#{MC}class C\n  include M\n  def title = 1\n  def two = title\nend\nclass D < C\n  prepend M if true\nend\n", "D.new.two", "::C#two"]
].freeze
