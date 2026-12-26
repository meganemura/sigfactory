# A def with an exit that raises gives what its other exits give, nil for
# a raise under a modifier that does not run. An exit gives no value only
# where the call is Ruby's own raise or fail: each other case here puts a
# method of the project's own ahead of it, one way each.
# [name, source, run-time expression, target]
T = "  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\n"
CASES = [
  ["RE1 raise under a modifier", "class Q\n  def get(n = 1)\n    raise ArgumentError if n == 0\n  end\nend\n", "Q.new.get"],
  ["RE2 or raise", "class Q\n  def get(n = 1) = n == 1 ? \"a\" : raise(\"no\")\nend\n", "Q.new.get"],
  ["RE3 nil or raise", "class Q\n  def get(n = \"a\") = n.slice(0) || raise(\"no\")\nend\n", "Q.new.get"],
  ["RE4 every way raises", "class Q\n  def get(n = 1)\n    [1].each { return 4 }\n    raise \"no\"\n  end\nend\n", "Q.new.get"],
  ["RE5 superclass raise", "class P\n  def raise(*) = \"kept\"\nend\nclass Q < P\n#{T}end\n", "Q.new.get"],
  ["RE6 raise by attr_reader", "class Q\n  attr_reader :raise\n#{T.sub("raise ArgumentError", "raise")}end\n", "Q.new.get"],
  ["RE7 raise by alias", "class Q\n  def kept(*) = \"kept\"\n  alias raise kept\n#{T}end\n", "Q.new.get"],
  ["RE8 raise by alias_method", "class Q\n  def kept(*) = \"kept\"\n  alias_method :raise, :kept\n#{T}end\n", "Q.new.get"],
  ["RE9 raise by define_method", "class Q\n  define_method(:raise) { |*| \"kept\" }\n#{T}end\n", "Q.new.get"],
  ["RE11 raise of one object in the text", "class Q\n#{T}\n  def self.odd\n    q = new\n    def q.raise(*) = \"kept\"\n    q\n  end\nend\n", "Q.odd.get"],
  ["RE12 Kernel reopened", "module Kernel\n  def raise(*) = \"kept\"\nend\nclass Q\n#{T}end\n", "Q.new.get"],
  ["RE13 Object reopened", "class Object\n  def raise(*) = \"kept\"\nend\nclass Q\n#{T}end\n", "Q.new.get"],
  ["RE14 top level def", "def raise(*) = \"kept\"\nclass Q\n#{T}end\n", "Q.new.get"],
  ["RE15 extended object", "module Soft\n  def raise(*) = \"kept\"\nend\nclass Q\n#{T}\n  def self.odd = new.extend(Soft)\nend\n", "Q.odd.get"],
  ["RE16 refinement", "module Soft\n  refine Object do\n    def raise(*) = \"kept\"\n  end\nend\nusing Soft\nclass Q\n#{T}end\n", "Q.new.get"],
  ["RE17 delegated raise", "require \"forwardable\"\nclass Kept\n  def raise(*) = \"kept\"\nend\nclass Q\n  extend Forwardable\n  def initialize = @kept = Kept.new\n  def_delegators :@kept, :raise\n#{T}end\n", "Q.new.get"],
  ["RE18 Struct member", "Q = Struct.new(:raise) do\n#{T.sub("raise ArgumentError", "raise")}end\n", "Q.new(\"kept\").get"],
  ["RE19 a class method raise", "class Q\n  def self.raise(*) = \"kept\"\n  def self.get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  end\nend\n", "Q.get", "Q.get"],
  ["RE20 raise in a thread", "class Q\n  def get(t = Thread.new { sleep }) = t.nil? ? 1 : t.raise(\"no\")\nend\n", "Q.new.get"],
  ["RE21 ensure returns", "class Q\n  def get(n = 1)\n    if n == 0\n      1\n    else\n      raise ArgumentError\n    end\n  ensure\n    return \"kept\"\n  end\nend\n", "Q.new.get"],
  ["RE22 rescue modifier", "class Q\n  def get(n = 1) = (n == 0 ? 1 : raise(ArgumentError)) rescue \"kept\"\nend\n", "Q.new.get"],
  ["RE23 fail of the app", "class Q\n  def fail(*) = \"kept\"\n  def get(n = 1) = n == 0 ? 1 : fail(\"no\")\nend\n", "Q.new.get"],
  ["RE24 a prepended singleton", "module Soft\n  def raise(*) = \"kept\"\nend\nclass Q\n  def self.get(n = 1) = n == 0 ? 1 : raise(ArgumentError)\nend\nQ.singleton_class.prepend(Soft)\n", "Q.get", "Q.get"],
  ["RE25 Kernel.raise", "class Q\n  def get(n = 0) = n == 0 ? 1 : Kernel.raise(\"no\")\nend\n", "Q.new.get"],
  ["RE26 an untyped error", "class Q\n  def get(n = 0, e: nil) = n == 0 ? 1 : raise(e)\nend\n", "Q.new.get"],
  ["RE27 instance_exec with another self", "class Kept\n  def raise(*) = \"kept\"\nend\nclass Q\n  def get(n = 1) = Kept.new.instance_exec { n == 0 ? 1 : raise(ArgumentError) }\nend\n", "Q.new.get"],
  ["RE28 a block in a module body", "module M\n  def get(n = 1) = n == 0 ? 1 : raise(ArgumentError)\nend\nclass Q\n  include M\n  def raise(*) = \"kept\"\nend\n", "Q.new.get", "M#get"],
  ["RE29 throw past", "class Q\n  def get(n = 1) = catch(:x) { n == 0 ? 1 : raise(Odd) }\nend\nclass Odd < StandardError\n  def self.exception(*) = throw(:x, \"kept\")\nend\n", "Q.new.get"],
  ["RE30 every arm raises", "class Q\n  def get(n = 1)\n    return \"kept\" if n == 1\n    if n == 0 then raise(\"a\") else raise(\"b\") end\n  end\nend\n", "Q.new.get"]
].freeze
