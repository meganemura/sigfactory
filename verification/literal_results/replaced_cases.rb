# frozen_string_literal: true

# Another body of the same class of values stands behind the name: the class
# (`::Symbol`) holds for both, and the union of one text's literals does not.
# In the form of bin/probe, with --env SIGFACTORY_LITERAL_RESULTS=1.
one = "  def way(up = false) = up ? :asc : :desc\n"
two = "  def way(up = false) = up ? :other : :another\n"
odd = "  def way(_up = false) = :other\n"
call = "Q.new.way"
CASES = [
  ["plain", "class Q\n#{one}end\n", call, "Q#way"],
  ["a later def, one literal", "class Q\n#{one}#{odd}end\n", call, "Q#way"],
  ["a later def, two literals", "class Q\n#{one}#{two}end\n", call, "Q#way"],
  ["a later def, a symbol made", "class Q\n#{one}  def way(up = false) = up.to_s.to_sym\nend\n", call, "Q#way"],
  ["an earlier def", "class Q\n#{odd}#{one}end\n", call, "Q#way"],
  ["the class reopened", "class Q\n#{one}end\nclass Q\n#{odd}end\n", call, "Q#way"],
  ["the class reopened by its path", "class Q\n#{one}end\nclass ::Q\n#{two}end\n", call, "Q#way"],
  ["a def under a test", "class Q\n#{one}  if RUBY_VERSION > \"1\"\n  #{odd}  end\nend\n", call, "Q#way"],
  ["a def in each branch", "class Q\n  if RUBY_VERSION < \"1\"\n  #{one}  else\n  #{odd}  end\nend\n", call, "Q#way"],
  ["a def in a def", "class Q\n#{one}  def go\n  #{odd}  end\nend\n", "Q.new.then { |q| q.go; q.way }", "Q#way"],
  ["a def in a block", "class Q\n#{one}  [1].each do\n  #{odd}  end\nend\n", call, "Q#way"],
  ["class_eval", "class Q\n#{one}end\nQ.class_eval do\n#{odd}end\n", call, "Q#way"],
  ["define_method", "class Q\n#{one}  define_method(:way) { :other }\nend\n", call, "Q#way"],
  ["an alias", "class Q\n#{one}  def odd = :other\n  alias way odd\nend\n", call, "Q#way"],
  ["an alias of it", "class Q\n#{one}  alias go way\nend\n", "Q.new.go", "Q#go"],
  ["an alias, then a later def", "class Q\n#{one}  alias go way\n#{odd}end\n", "Q.new.go", "Q#go"],
  ["a subclass", "class Q\n#{one}end\nclass R < Q\n#{odd}end\n", "R.new.way", "Q#way"],
  ["a subclass with two literals", "class Q\n#{one}end\nclass R < Q\n#{two}end\n", "R.new.way", "Q#way"],
  ["the superclass's", "class P\n#{odd}end\nclass Q < P\n#{one}end\n", "P.new.way", "P#way"],
  ["a subclass that calls super", "class Q\n#{one}end\nclass R < Q\n  def way(up = false) = super == :asc ? :other : :another\nend\n", "R.new.way", "Q#way"],
  ["an includer", "module M\n#{one}end\nclass Q\n  include M\n#{odd}end\n", call, "M#way"],
  ["a module over it", "module M\n#{odd}end\nclass Q\n  prepend M\n#{one}end\n", call, "Q#way"],
  ["an extender", "module M\n#{one}end\nclass Q\n  extend M\n  def self.way = :other\nend\n", "Q.way", "M#way"],
  ["a singleton def in the text", "class Q\n#{one}  def self.make\n    q = new\n    def q.way = :other\n    q\n  end\nend\n", "Q.make.way", "Q#way"],
  ["Class.new of it", "class Q\n#{one}end\nODD = Class.new(Q) do\n#{odd}end\n", "ODD.new.way", "Q#way"],
  ["module_function", "module Q\n  module_function\n#{one}end\n", "Q.way", "Q.way"],
  ["module_function, a later def", "module Q\n  module_function\n#{one}  def self.way = :other\nend\n", "Q.way", "Q.way"],
  ["the class's own twice", "class Q\n  def self.way = rand > 2 ? :asc : :desc\n  class << self\n    def way = :other\n  end\nend\n", "Q.way", "Q.way"],
  ["a reader over it", "class Q\n#{one}  attr_reader :way\n  def initialize = @way = :other\nend\n", call, "Q#way"],
  ["a struct's member", "class Q < Struct.new(:way)\n#{one}end\n", "Q.new(:other).way", "Q#way"],
  ["a struct's block", "Q = Struct.new(:way) do\n#{one}end\n", "Q.new(:other).way", "Q#way"],
  ["numbers, a later def", "class Q\n  def way(up = false) = up ? 1 : 2\n  def way(_up = false) = 3\nend\n", call, "Q#way"],
  ["with nil, a later def", "class Q\n  def way(up = false)\n    return if up.nil?\n    up ? :asc : :desc\n  end\n  def way(up = false) = up ? nil : :other\nend\n", call, "Q#way"],
  ["undef and a missing one", "class Q\n#{one}  undef_method :way\n  def method_missing(*) = :other\n  def respond_to_missing?(*) = true\nend\n", call, "Q#way"],
  ["two files' worth of one name", "class Q\n#{one}end\nclass R\n#{odd}end\n", "R.new.way", "R#way"]
].freeze
