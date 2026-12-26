# frozen_string_literal: true

# `||=` and `&&=` as a value. The checker takes the type from the value
# written alone, though the old one may be the list.
q = ->(bad, more = "") { "class Q\n  attr_accessor :held\n  def initialize = @l = [1]\n  def go = @l.last\n  def bad\n    #{bad.gsub("\n", "\n    ")}\n    1\n  end\n#{more}end\n" }
add = "  def add(v) = v << \"t\"\n"
CASES = {
  "control" => q["y = +\"s\"\ny << \"t\""],
  "or" => q["x = @l\ny = (x ||= +\"s\")\ny << \"t\""], "or, no parentheses" => q["x = @l\ny = x ||= +\"s\"\ny << \"t\""], "or, direct" => q["x = @l\n(x ||= +\"s\") << \"t\""], "or, handed" => q["x = @l\nadd(x ||= +\"s\")", add], "or, alone, then read" => q["x = @l\nx ||= +\"s\"\nx << \"t\""], "or, alone, then name" => q["x = @l\nx ||= +\"s\"\ny = x\ny << \"t\""],
  "or, parameter" => q["take(@l)", "  def take(x)\n    y = (x ||= +\"s\")\n    y << \"t\"\n  end\n"], "or, default parameter" => q["take(@l)", "  def take(x = nil)\n    x ||= +\"s\"\n    x << \"t\"\n  end\n"], "or, default parameter, name" => q["take(@l)", "  def take(x = nil)\n    x ||= +\"s\"\n    y = x\n    y << \"t\"\n  end\n"],
  "or, hash" => q["h = { a: @l }\ny = (h[:a] ||= +\"s\")\ny << \"t\""], "or, hash ivar" => q["@h = { a: @l }\ny = (@h[:a] ||= +\"s\")\ny << \"t\""], "or, attribute" => q["self.held = @l\ny = (self.held ||= +\"s\")\ny << \"t\""], "or, attribute, other" => q["o = Q.new\no.held = @l\ny = (o.held ||= +\"s\")\ny << \"t\""],
  "or, ivar" => q["@m = @l\ny = (@m ||= +\"s\")\ny << \"t\""], "or, ivar, other def" => q["keep\ny = (@m ||= +\"s\")\ny << \"t\"", "  def keep = @m = @l\n"], "or, ivar, handed" => q["keep\nadd(@m ||= +\"s\")", "  def keep = @m = @l\n#{add}"], "or, ivar, direct" => q["keep\n(@m ||= +\"s\") << \"t\"", "  def keep = @m = @l\n"], "or, ivar, method" => q["keep\ny = text\ny << \"t\"", "  def keep = @m = @l\n  def text = (@m ||= +\"s\")\n"], "or, ivar, method inner" => q["keep\ny = text\ny << \"t\"", "  def keep = @m = @l\n  def text\n    v = (@m ||= +\"s\")\n    v\n  end\n"],
  "or, global" => q["$m = @l\ny = ($m ||= +\"s\")\ny << \"t\""], "or, class variable" => q["@@m = @l\ny = (@@m ||= +\"s\")\ny << \"t\""], "or, constant" => q["y = (M ||= +\"s\")\ny << \"t\"", "  M = [1]\n"],
  "or, multiple" => q["x = @l\ny, z = (x ||= +\"s\"), 1\ny << \"t\""], "or, tap" => q["x = @l\n(x ||= +\"s\").tap { |v| v << \"t\" }"], "or, each" => q["x = @l\n[(x ||= +\"s\")].each { |v| v << \"t\" }"], "or, if" => q["x = @l\nif (y = (x ||= +\"s\"))\n  y << \"t\"\nend"], "or, in a block" => q["x = @l\n[1].each { y = (x ||= +\"s\"); y << \"t\" }"],
  "and" => q["x = @l\ny = (x &&= x)\ny << \"t\""], "or, nested" => q["x = @l\ny = (z = (x ||= +\"s\"))\ny << \"t\""], "or, ternary" => q["x = @l\ny = true ? (x ||= +\"s\") : +\"u\"\ny << \"t\""], "or, keyword" => q["x = @l\ntake(v: (x ||= +\"s\"))", "  def take(v:) = v << \"t\"\n"], "or, integer" => q["x = @l\ny = (x ||= 1)\ny << \"t\""], "or, nil" => q["x = @l\ny = (x ||= nil)\ny << \"t\""],
  "or, local list" => ["class Q\n  def go\n    x = [1]\n    y = (x ||= +\"s\")\n    y << \"t\"\n    x.last\n  end\nend\n"][0], "or, record's place" => q["x = [@l]\ny = (x[0] ||= +\"s\")\ny << \"t\""]
}.map { |n, s| [n, s, s.include?("def bad") ? "q = Q.new; q.bad; q.go" : "Q.new.go", "Q#go"] }.freeze
