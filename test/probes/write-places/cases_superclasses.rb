# A superclass that is an expression: the class may be below any class.
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\nend\n"
B = ->(s, pre = "") { "#{CR}#{pre}class Box < #{s}\n  def poke = @x = \"s\"\nend\n" }
X = "b = Box.new; b.poke; b.v"
CASES = [
  ["U0 control", CR + "class Box\n  def poke = @x = \"s\"\nend\n", "Crate.new.v", "Crate#v"],
  ["U1 a method call", B.("pick", "def pick = Crate\n"), X, "Crate#v"],
  ["U2 an index", B.("[Crate][0]"), X, "Crate#v"],
  ["U3 a local", B.("k", "k = Crate\n"), X, "Crate#v"],
  ["U4 const_get", B.("Object.const_get(:Crate)"), X, "Crate#v"],
  ["U5 parens", B.("(Crate)"), X, "Crate#v"],
  ["U6 a conditional", B.("(true ? Crate : Object)"), X, "Crate#v"],
  ["U7 Class.new", B.("Class.new(Crate)"), X, "Crate#v"],
  ["U8 self::", B.("self.class.const_get(:Crate)"), X, "Crate#v"],
]
