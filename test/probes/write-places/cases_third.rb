# More ways to a write on an object that the text does not show.
SET = "  def store(n, v) = instance_variable_set(\"@\#{n}\", v)\n"
PK = "  def poke = @x = \"s\"\n"
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\nend\n"
MO = "module Keeps\n#{SET}end\nclass Tin\n  include Keeps\nend\n"
MP = "module Keeps\n#{PK}end\nclass Tin\n  include Keeps\nend\n"
TR = "module Other\n#{SET}end\nmodule Keeps\n  include Other\nend\nclass Tin\n  include Keeps\nend\n"
EX = "c = Crate.new; c.store(:x, \"s\"); c.v"
PX = "c = Crate.new; c.poke; c.v"
LS = "c = Lid.new; c.store(:x, \"s\"); c.v"
LP = "c = Lid.new; c.poke; c.v"
YB = "class Box\n  def fill(c)\n    @c = c\n    around { @x = \"s\" }\n  end\n  def around = yield\nend\n"
OV = "class Lid < Box\n  def around(&b) = @c.instance_exec(&b)\nend\n"
YX = "c = Crate.new; Lid.new.fill(c); c.v"
CASES = [
  ["F1 superclass in a proc, reopened at the top", CR + "PR = proc { class Lid < Crate; end }\nPR.call\nclass Lid\n#{SET}end\n", LS, "Crate@x"],
  ["F2 the same, plain write", CR + "PR = proc { class Lid < Crate; end }\nPR.call\nclass Lid\n#{PK}end\n", LP, "Crate@x"],
  ["F3 superclass under a condition", CR + "if RUBY_VERSION > \"1\"\n  class Lid < Crate\n  end\nend\nclass Lid\n#{SET}end\n", LS, "Crate@x"],
  ["F4 superclass by const_set of Class.new", CR + "Object.const_set(:Lid, Class.new(Crate))\nclass Lid\n#{SET}end\n", LS, "Crate@x"],
  ["F5 dup of the class", CR + "Lid = Crate.dup\nclass Lid\n#{SET}end\n", LS, "Crate@x"],
  ["F6 superclass a local's class in a begin", CR + "begin\n  class Lid < Crate\n  end\nrescue TypeError\n  nil\nend\nclass Lid\n#{PK}end\n", LP, "Crate@x"],
  ["G1 compact path, include resolves outside", CR + "module Yard\n  module Keeps\n  end\nend\n" + MO + "class Yard::Lid < Crate\n  include Keeps\nend\n", "c = Yard::Lid.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["G2 compact path, superclass resolves outside", CR + "module Yard\n  class Base\n  end\nend\nclass Base < Crate\nend\nclass Yard::Lid < Base\n#{PK}end\n", "c = Yard::Lid.new; c.poke; c.v", "Crate@x"],
  ["G3 include found through the superclass", "module Keeps\nend\nclass Shed\n  module Keeps\n  #{SET}  end\nend\nclass Tin\n  include Shed::Keeps\nend\nclass Crate < Shed\n  include Keeps\n  def initialize = @x = 1\n  def v = @x\nend\n", EX, "Crate@x"],
  ["G4 the same, plain write", "module Keeps\nend\nclass Shed\n  module Keeps\n  #{PK}  end\nend\nclass Tin\n  include Shed::Keeps\nend\nclass Crate < Shed\n  include Keeps\n  def initialize = @x = 1\n  def v = @x\nend\n", PX, "Crate@x"],
  ["G5 class << c includes, transitive", CR + TR + "class Box\n  def open(c)\n    class << c\n      include Keeps\n    end\n  end\nend\n", "c = Crate.new; Box.new.open(c); c.store(:x, \"s\"); c.v", "Crate@x"],
  ["G6 prepend transitive", CR + TR + "class Crate\n  prepend Keeps\nend\n", EX, "Crate@x"],
  ["G7 refinement imports, transitive control", CR + TR + "class Crate\n  include Keeps\nend\n", EX, "Crate@x"],
  ["G8 writer included in Object, plain", CR + MP + "class Object\n  include Keeps\nend\n", PX, "Crate@x"],
  ["G9 writer included in Object, by name", CR + MO + "class Object\n  include Keeps\nend\n", EX, "Crate@x"],
  ["G10 writer included in Kernel, plain", CR + MP + "module Kernel\n  include Keeps\nend\n", PX, "Crate@x"],
  ["G11 second name, plain write, transitive", CR + MP + "Al = Keeps\nmodule Mid\n  include Al\nend\nclass Crate\n  include Mid\nend\n", PX, "Crate@x"],
  ["G12 second name mixed in from outside, plain", CR + MP + "Al = Keeps\nCrate.include(Al)\n", PX, "Crate#v"],
  ["G13 second name mixed in from outside, by name", CR + MO + "Al = Keeps\nCrate.include(Al)\n", EX, "Crate@x"],
  ["G14 a dup of the module, plain", CR + MP + "Al = Keeps.dup\nclass Crate\n  include Al\nend\n", PX, "Crate#v"],
  ["G15 the module from a method", CR + MO + "class Box\n  def self.pick = Keeps\nend\nclass Crate\n  include Box.pick\nend\n", EX, "Crate@x"],
  ["Y0 control a loaded text of nothing", { "lib/probe.rb" => CR + YB + "class Lid < Box\nend\nload File.join(__dir__, \"plug.txt\")\n", "lib/plug.txt" => "PLUG = 1\n" }, YX, "Crate@x"],
  ["Y10 a yielder replaced in a loaded text", { "lib/probe.rb" => CR + YB + "class Lid < Box\nend\nload File.join(__dir__, \"plug.txt\")\n", "lib/plug.txt" => OV }, YX, "Crate@x"],
  ["Y11 the same by a computed path", { "lib/probe.rb" => CR + YB + "class Lid < Box\nend\nDir[File.join(__dir__, \"*.\" + %w[c o n f].join)].each { |f| load f }\n", "lib/plug.conf" => OV }, YX, "Crate@x"],
  ["Y11b control a computed path", { "lib/probe.rb" => CR + YB + "class Lid < Box\nend\nDir[File.join(__dir__, \"*.\" + %w[c o n f].join)].each { |f| load f }\n", "lib/plug.conf" => "PLUG = 1\n" }, YX, "Crate@x"],
  ["Y12 a plain write in a loaded text", { "lib/probe.rb" => CR + "load File.join(__dir__, \"plug.txt\")\n", "lib/plug.txt" => "class Crate\n#{PK}end\n" }, PX, "Crate@x"],
  ["Y13 a yielder replaced from bin/", { "lib/probe.rb" => CR + YB + "class Lid < Box\nend\nload File.expand_path(\"../bin/plug\", __dir__)\n", "bin/plug" => "#!/usr/bin/env ruby\n" + OV }, YX, "Crate@x"],
  ["X1 a yielder of a module, extended object", CR + "module Arounds\n  def around = yield\nend\nclass Box\n  include Arounds\n  def fill(c) = around { c.v; @x = \"s\" }\nend\nclass Crate\n  include Arounds\n  def poke = around { @x = \"s\" }\nend\n", PX, "Crate@x"],
  ["X2 a yielder run on a subclass, writes there", CR + "class Lid < Crate\n  def around = yield\n  def poke = around { @x = \"s\" }\nend\n", LP, "Crate@x"],
  ["X3 a yielder at the top of the file", CR + "def around = yield\ndef poke\n  around { @x = \"s\" }\nend\n", "c = Crate.new; c.send(:poke); c.v", "Crate@x"],
  ["X4 the top-level def, writer called on self", CR + "class Crate\n  def go = poke_it\nend\ndef poke_it\n  tap { @x = \"s\" }\nend\n", "c = Crate.new; c.go; c.v", "Crate@x"],
  ["X5 def in a def on another self", CR + "class Box\n  def arm\n    def late\n      tap { @x = \"s\" }\n    end\n  end\nend\n", "Crate.new.v", "Crate@x"],
  ["X6 a method object of a kept-block def, on a subclass via define_method", CR + "class Crate\n  def poke(list) = list.each_with_index { |a, i| @x = a if i.zero? }\nend\n", "c = Crate.new; c.poke([\"s\"]); c.v", "Crate@x"],
  ["X7 attr_writer in a late transitive module", CR + "module Other\n  attr_writer :x\nend\nmodule Keeps\n  include Other\nend\nclass Tin\n  include Keeps\nend\nCrate.include(Keeps)\n", "c = Crate.new; c.x = \"s\"; c.v", "Crate@x"],
  ["X8 attr_writer in a module by a second name", CR + "module Keeps\n  attr_writer :x\nend\nclass Tin\n  include Keeps\nend\nAl = Keeps\nclass Crate\n  include Al\nend\n", "c = Crate.new; c.x = \"s\"; c.v", "Crate@x"],
  ["X9 a kept block of a list from a splat", CR + "class Box\n  def fill(*list) = list.each { |i| @x = i.to_s }\nend\n", "Box.new.fill(1); Crate.new.v", "Crate@x"],
]
