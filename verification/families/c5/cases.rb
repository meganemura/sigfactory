G = ->(b) { "class Go\n  def go\n    #{b}\n  end\nend\n" }
ON = "module ActiveSupport\n  def self.on_load(*) = yield\nend\n"
OFF = "module ActiveSupport\n  def self.on_load(*) = nil\nend\n"
L = ->(b) { "ActiveSupport.on_load(:rows) do\n#{b}end\n" }
BASE = "class Base\n  def title = :base\n  def label = title\nend\n"
A1 = "class A\n  def title = \"t\"\n  def label = title\nend\n"
CASES = [
  ["ctl on_load", "#{ON}#{L.("  class Box\n    def title = \"t\"\n  end\n")}", "Box.new.title", "::Box#title"],
  ["def under a false if", "#{ON}#{BASE}#{L.("  class Box < Base\n    def title = \"t\" if defined?(Nope)\n  end\n")}", "Box.new.title", "::Box#title"],
  ["def under unless method_defined", "#{ON}#{BASE}#{L.("  class Box < Base\n    unless method_defined?(:title)\n      def title = \"t\"\n    end\n  end\n")}", "Box.new.title", "::Box#title"],
  ["library def under a false if", "#{ON}#{L.("  class Box\n    def to_s = :box if defined?(Nope)\n  end\n")}", "Box.new.to_s", "::Box#to_s"],
  ["library def under a false if, no block", "class Box\n  def to_s = :box if defined?(Nope)\nend\n", "Box.new.to_s", "::Box#to_s"],
  ["removed", "#{ON}#{BASE}#{L.("  class Box < Base\n    def title = \"t\"\n    remove_method :title\n  end\n")}", "Box.new.title", "::Box#title"],
  ["answered below", "#{ON}#{L.("  class Box\n    def title = \"t\"\n    def label = title\n  end\n  class Lid < Box\n    def title = 1\n  end\n")}", "Lid.new.label", "::Box#label"],
  ["a class below a plain one", "#{ON}#{A1}#{L.("  class B < A\n    def title = 1\n  end\n")}", "B.new.label", "::A#label"],
  ["never run, eval of a write", "#{OFF}#{BASE}eval(\"Box = Class.new(Base)\")\n#{L.("  class Box\n    def title = \"t\"\n  end\n")}#{G.("Box.new.title")}", "Go.new.go", "::Go#go"],
  ["never run, const_set by a string send", "#{OFF}#{BASE}Object.public_send(\"const_set\", \"Box\", Class.new(Base))\n#{L.("  class Box\n    def title = \"t\"\n  end\n")}#{G.("Box.new.title")}", "Go.new.go", "::Go#go"],
  ["never run, a loaded library with no signature", "#{OFF}#{L.("  class DidYouMean::SpellChecker\n    def correct(word) = 1\n  end\n")}#{G.("DidYouMean::SpellChecker.new(dictionary: %w[a]).correct(\"a\")")}", "Go.new.go", "::Go#go"],
  ["never run, a library module statement", "#{OFF}#{L.("  module DidYouMean\n    module Jaro\n      def self.distance(a, b) = :mine\n    end\n  end\n")}#{G.("DidYouMean::Jaro.distance(\"a\", \"a\")")}", "Go.new.go", "::Go#go"],
  ["never run, a required library", "require \"irb\"\n#{OFF}#{L.("  class IRB::Color\n    def self.clear(*) = 1\n  end\n")}#{G.("IRB::Color.clear")}", "Go.new.go", "::Go#go"],
  ["plain statement reopens a library, not loaded", "class DidYouMean::SpellChecker\n  def correct(word) = 1\nend\n#{G.("DidYouMean::SpellChecker.new(dictionary: %w[a]).correct(\"a\")")}", "Go.new.go", "::Go#go"],
  ["called before the def in the class", "#{ON}#{BASE}#{L.("  class Box < Base\n    FIRST = new.title\n    def title = \"t\"\n  end\n")}", "Box::FIRST", "::Box#title"],
  ["superclass by a block parameter", "module ActiveSupport\n  def self.on_load(*) = yield(Base)\nend\n#{BASE}ActiveSupport.on_load(:rows) do |k|\n  class Box < k\n    def two = title\n    def title = 1\n  end\nend\nclass Lid < Box\n  def title = :lid\nend\n", "Lid.new.two", "::Box#two"],
  ["super in a class of a block", "#{ON}#{BASE}#{L.("  class Box < Base\n    def title = super\n  end\n")}", "Box.new.title", "::Box#title"],
  ["super into a computed method in a block", "#{ON}class Base\n  define_method(:to_s) { :base }\nend\n#{L.("  class Box < Base\n    def to_s = super\n  end\n")}", "Box.new.to_s", "::Box#to_s"],
  ["a module in a block with super", "#{ON}#{L.("  module Up\n    def to_s = super\n  end\n")}class Q\n  def to_s = :q\nend\nclass R < Q\n  include Up\nend\n", "R.new.to_s", "::Up#to_s"],
  # D: how a body below comes from a module included by a statement that is not at the top
  ["conditional include below of another module", "#{A1}module N\n  def title = 1\nend\nclass B < A\n  include N if true\nend\n", "B.new.label", "::A#label"],
  ["conditional include below, typed family", "#{A1}class Z < A\n  def title = :z\nend\nmodule N\n  def title = 1\nend\nclass B < A\n  include N if true\nend\n", "B.new.label", "::A#label"],
  ["library name, conditional include below", "class Id\n  def to_s = :id\n  def label = to_s\nend\nmodule N\n  def to_s = 1\nend\nclass B < Id\n  include N if true\nend\n", "B.new.label", "::Id#label"],
  ["conditional include, super", "module N\n  def to_s = 1\nend\nclass B\n  include N if true\n  def to_s = super\nend\n", "B.new.to_s", "::B#to_s"],
  ["a class in a block below, library name", "class Id\n  def to_s = :id\n  def label = to_s\nend\n[1].each do\n  class B < Id\n    def to_s = 1\n  end\nend\n", "B.new.label", "::Id#label"],
  # below by library class or method
  ["alias to a library's method below", "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\n  alias title hash\nend\n", "B.new.label", "::A#label"],
  ["alias to a library's method, library name", "class A\n  def to_s = :a\n  def label = to_s\nend\nclass B < A\n  alias to_s inspect\nend\n", "B.new.label", "::A#label"],
  ["alias_method in the class to a library name", "class A\n  def title = \"t\"\n  alias_method :to_s, :hash\n  def label = to_s\nend\n", "A.new.label", "::A#label"],
  ["alias of an overridden library method, below", "class A\n  def to_s = :a\n  alias name to_s\n  def label = name\nend\nclass B < A\n  def to_s = 1\nend\n", "B.new.label", "::A#label"],
  ["alias under a library name of a method overridden", "class A\n  def one = :a\n  alias to_s one\n  def label = to_s\nend\nclass B < A\n  def to_s = 1\nend\n", "B.new.label", "::A#label"],
  ["Comparable == over the class above", "class Id\n  def ==(other) = :same\n  def label = self == 1\nend\nclass Sub < Id\n  include Comparable\nend\n", "Sub.new.label", "::Id#label"],
  ["library class method by extend, hash", "module Keyed\n  def hash = :k\n  def label = hash\nend\nclass Id\n  include Keyed\nend\nclass Sub < Struct.new(:hash)\n  include Keyed\nend\n", "Sub.new(1).label", "::Keyed#label"],
  ["module over Array's method", "module Rowed\n  def first = :row\n  def label = first\nend\nclass Rows < Array\n  include Rowed\nend\n", "Rows.new([1]).label", "::Rowed#label"],
  ["module behind a library class below", "module Rowed\n  def to_s = :row\n  def label = to_s\nend\nclass Rows < Array\nend\nRows.include(Rowed)\n", "Rows.new([1]).label", "::Rowed#label"],
  ["module in a class whose own library mixin comes later", "module Rowed\n  def count = :row\n  def label = count\nend\nclass Rows\n  include Rowed\n  include Enumerable\n  def each = yield(1)\nend\n", "Rows.new.label", "::Rowed#label"],
  ["module with ==, Comparable later", "module Same\n  def ==(other) = :same\n  def label = self == 1\nend\nclass Rows\n  include Same\n  include Comparable\n  def <=>(other) = 0\nend\n", "Rows.new.label", "::Same#label"]
].freeze
