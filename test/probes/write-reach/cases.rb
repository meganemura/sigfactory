# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A block that writes a variable, with SIGFACTORY_WRITE_REACH=1: which self it runs with. The controls, first, must keep a type.
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\n"
EX = "c = Crate.new; c.poke; c.v"
# A class with a method that writes a String to @x from a block of `on`.
W = ->(call, more = "") { "#{CR}#{more}end\nclass Box\n  def fill(c)\n    #{call}\n  end\nend\n" }
WX = "c = Crate.new; Box.new.fill(c); c.v"
CASES = [
  ["B0 control each on a list", W.("[1].each { |i| @x = i.to_s }"), WX, "Crate@x"],
  ["B0b control tap", W.("tap { @x = \"s\" }"), WX, "Crate@x"],
  ["B0c control app method that yields", W.("around { @x = \"s\" }\n  end\n  def around\n    yield"), WX, "Crate@x"],
  ["B1 instance_exec of a kept block", W.("c.run { @x = \"s\" }", "  def run(&b) = instance_exec(&b)\n"), WX, "Crate@x"],
  ["B2 each redefined on Array", "class Array\n  def each(&b) = first.instance_exec(&b)\nend\n" + W.("[c].each { @x = \"s\" }"), WX, "Crate@x"],
  ["B3 tap redefined on the class", W.("tap2(c)\n  end\n  def tap(&b) = @c.instance_exec(&b)\n  def tap2(c)\n    @c = c\n    tap { @x = \"s\" }"), WX, "Crate@x"],
  ["B4 tap redefined through a subclass", CR + "end\nclass Box\n  def fill(c)\n    @c = c\n    tap { @x = \"s\" }\n  end\nend\nclass Lid < Box\n  def tap(&b) = @c.instance_exec(&b)\nend\n", "c = Crate.new; Lid.new.fill(c); c.v", "Crate@x"],
  ["B5 tap prepended", CR + "end\nmodule Over\n  def tap(&b) = @c.instance_exec(&b)\nend\nclass Box\n  prepend Over\n  def fill(c)\n    @c = c\n    tap { @x = \"s\" }\n  end\nend\n", WX, "Crate@x"],
  ["B6 prepend in a file that computes the module", CR + "end\nmodule Over\n  def tap(&b) = @c.instance_exec(&b)\nend\nclass Box\n  def fill(c)\n    @c = c\n    tap { @x = \"s\" }\n  end\nend\nBox.prepend(Object.const_get([\"Ov\", \"er\"].join))\n", WX, "Crate@x"],
  ["B7 a singleton method on the object", W.("list = [1]\n    def list.each(&b) = $c.instance_exec(&b)\n    $c = c\n    list.each { @x = \"s\" }"), WX, "Crate@x"],
  ["B8 a list of a subclass of Array", "class Row < Array\n  def each(&b) = first.instance_exec(&b)\nend\n" + W.("Row.new([c]).each { @x = \"s\" }"), WX, "Crate@x"],
  ["B9 the yielder is overridden below", W.("around(c) { @x = \"s\" }\n  end\n  def around(c)\n    yield") + "class Lid < Box\n  def around(c, &b) = c.instance_exec(&b)\nend\n", "c = Crate.new; Lid.new.fill(c); c.v", "Crate@x"],
  ["B10 the yielder hands Proc.new-like on", W.("around(c) { @x = \"s\" }\n  end\n  def around(c, &)\n    c.instance_exec(&)"), WX, "Crate@x"],
  ["B11 a yielder that forwards", W.("around(c) { @x = \"s\" }\n  end\n  def go(c, &b) = c.instance_exec(&b)\n  def around(...) = go(...)\n  def pad\n    1"), WX, "Crate@x"],
  ["B12 block_given binding", W.("around(c) { @x = \"s\" }\n  end\n  def around(c)\n    yield\n    c.instance_exec(&method(:around).to_proc) if false\n    c"), WX, "Crate@x"],
  ["B13 two calls of a name on a line", W.("c.each { @x = \"s\" }; [1].each { @x = \"t\" }", "  def each(&b) = instance_exec(&b)\n"), WX, "Crate@x"],
  ["B14 a kept block around one that is not", W.("[1].each { c.instance_exec { @x = \"s\" } }"), WX, "Crate@x"],
  ["B15 one that is not around a kept block", W.("c.instance_exec { [1].each { @x = \"s\" } }"), WX, "Crate@x"],
  ["B16 a kept block in a define_method", W.("Crate.define_method(:poke) { [1].each { @x = \"s\" } }\n    c.poke"), WX, "Crate@x"],
  ["B17 a kept block in a lambda", W.("l = -> { [1].each { @x = \"s\" } }\n    c.instance_exec(&l)"), WX, "Crate@x"],
  ["B18 class in a block of instance_exec", W.("c.instance_exec { Class.new { @x = 2.0 }; @x = \"s\" }"), WX, "Crate@x"],
  ["B19 Hash.new block", W.("h = Hash.new { @x = \"s\" }\n    c.instance_exec(&h.default_proc)"), WX, "Crate@x"],
  ["B20 each without a list hands an enumerator", W.("e = [1].each_with_index\n    e.with_index { @x = \"s\" }"), WX, "Crate@x"],
  ["B21 tap by an alias", "class Object\n  def run_on(&b) = $c.instance_exec(&b)\n  alias tap run_on\nend\n" + W.("$c = c\n    tap { @x = \"s\" }"), WX, "Crate@x"],
  ["B22 tap by define_method with a computed name", "%w[tap].each { |n| Kernel.define_method(n) { |&b| $c.instance_exec(&b) } }\n" + W.("$c = c\n    tap { @x = \"s\" }"), WX, "Crate@x"],
  ["B23 a refinement of Array", "module Slow\n  refine Array do\n    def each(&b) = first.instance_exec(&b)\n  end\nend\nusing Slow\n" + W.("[c].each { @x = \"s\" }"), WX, "Crate@x"],
  ["B24 method_missing answers", W.("Fwd.new(c).each { @x = \"s\" }") + "class Fwd < BasicObject\n  def initialize(c) = @c = c\n  def method_missing(*, &b) = @c.instance_exec(&b)\nend\n", WX, "Crate@x"],
  ["B25 the yielder's name on a module mixed in later", CR + "end\nmodule Over\nend\nclass Box\n  include Over\n  def fill(c) = around(c) { @x = \"s\" }\n  def around(c) = yield\nend\nclass Lid < Box\nend\nOver.define_method(:around) { |c, &b| c.instance_exec(&b) }\nLid.include(Module.new { def around(c, &b) = c.instance_exec(&b) })\n", "c = Crate.new; Lid.new.fill(c); c.v", "Crate@x"],
  ["B26 the yielder is a class method and an object has its own", CR + "end\nclass Box\n  def self.around(c) = yield\n  def fill(c) = self.class.around(c) { @x = \"s\" }\nend\nclass Lid < Box\nend\nLid.define_singleton_method(:around) { |c, &b| c.instance_exec(&b) }\n", "c = Crate.new; Lid.new.fill(c); c.v", "Crate@x"],
  ["B27 write by ||= in a kept block on a subclass", CR + "  def poke = tap { set }\nend\nclass Lid < Crate\n  def set = [1].each { @x = \"s\" }\nend\n", "c = Lid.new; c.poke; c.v", "Crate@x"],
  ["B28 multiple assignment in a kept block", CR + "  def poke = tap { @x, @y = \"s\", 1 }\nend\n", EX, "Crate@x"],
  ["B29 a write in a pattern", CR + "  def poke\n    [\"s\"].each { |s| for @x in [s] do end }\n  end\nend\n", EX, "Crate@x"],
  ["B30 a rescue into the variable", CR + "  def poke\n    [1].each { begin; raise \"s\"; rescue => @x; end }\n  end\nend\n", EX, "Crate@x"],
]
