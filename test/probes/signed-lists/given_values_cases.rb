# frozen_string_literal: true

# Other places where the type of a write is not that of the value given.
q = ->(bad, more = "") { "class Q\n  attr_accessor :held\n  def initialize = @l = [1]\n  def go = @l.last\n  def bad\n    #{bad.gsub("\n", "\n    ")}\n    1\n  end\n#{more}end\n" }
CASES = {
  "control" => q["y = +\"s\"\ny << \"t\""], "attribute write" => q["y = (self.name = @l)\ny << \"t\"", "  def name=(v)\n    @n = \"s\"\n  end\n"], "index write" => q["h = {}\ny = (h[:a] = @l)\ny << \"t\""], "initialize given" => q["b = Box.new(@l)\nb.t << \"t\"", "  Box = Struct.new(:t)\n"],
  "op write" => q["x = [@l]\ny = (x[0] &&= x[0])\ny << \"t\""], "last of a text's method" => q["y = \"a\".then { |s| s && @l }\ny << \"t\""], "swap" => q["a = @l\nb = +\"s\"\na, b = b, a\nb << \"t\""], "swap, name" => q["a = @l\nb = +\"s\"\na, b = b, a\ny = b\ny << \"t\""], "send given" => q["add(*[@l])", "  def add(v = +\"s\") = v << \"t\"\n"], "yielded" => q["each_one { |v| v << \"t\" }", "  def each_one\n    yield +\"s\"\n    yield @l\n  end\n"],
  "case" => q["x = @l\ny = case x when String then x else x end\ny << \"t\""], "or in the arguments" => q["x = @l\nadd(1, (x ||= +\"s\"))", "  def add(n, v) = v << \"t\"\n"], "or, twice" => q["x = @l\nx ||= +\"s\"\nx ||= +\"u\"\nx << \"t\""], "or, elements" => q["x = @l\n(x ||= +\"s\").each { |v| v }\nx << \"t\""], "or, method's end" => q["y = text(@l)\ny << \"t\"", "  def text(x) = (x ||= +\"s\")\n"], "or, returned" => q["y = text(@l)\ny << \"t\"", "  def text(x)\n    return (x ||= +\"s\")\n  end\n"]
}.map { |n, s| [n, s, "q = Q.new; q.bad; q.go", "Q#go"] }.freeze
