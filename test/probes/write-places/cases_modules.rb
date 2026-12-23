# A module mixed in late, with the modules it includes itself, or by a name that Ruby finds elsewhere.
SET = "  def store(n, v) = instance_variable_set(\"@\#{n}\", v)\n"
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\nend\n"
OT = "module Other\n#{SET}end\nmodule Keeps\n  include Other\nend\nclass Tin\n  include Keeps\nend\n"
RD = "module Reads\n  def start = @x = 1\n  def v = @x\nend\nclass Tin\n  include Reads\nend\n"
CASES = [
  ["M0 control nested module, no mix", CR + OT, "Crate.new.v", "Crate@x"],
  ["M1 extend an object with a module that includes the writer", CR + OT + "class Box\n  def open(c) = c.extend(Keeps)\nend\n", "c = Crate.new; Box.new.open(c); c.store(:x, \"s\"); c.v", "Crate@x"],
  ["M2 bind_call through the including module", CR + OT + "class Box\n  def open(c) = Keeps.instance_method(:store).bind_call(c, :x, \"s\")\nend\n", "c = Crate.new; Box.new.open(c); c.v", "Crate@x"],
  ["M3 Crate.include(Keeps) of a module that includes the writer", CR + OT + "Crate.include(Keeps)\n", "c = Crate.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["M4 include in included hook, transitive", CR + OT + "module More\n  def self.included(k) = k.include(Keeps)\nend\nclass Crate\n  include More\nend\n", "c = Crate.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["M5 append_features transitive", CR + OT + "Keeps.send(:append_features, Crate)\n", "c = Crate.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["M6 Class.new(Crate) with include, transitive", CR + OT + "class Box\n  def make = Class.new(Crate) { include Keeps }\nend\n", "c = Box.new.make.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["R0 control module variable", RD, "t = Tin.new; t.start; t.v", "Reads@x"],
  ["R1 extend self, singleton def writes", "module Reads\n  extend self\n  def start = @x = 1\n  def v = @x\n  def self.poke = @x = \"s\"\nend\n", "Reads.poke; Reads.v", "Reads@x"],
  ["R1b control extend self", "module Reads\n  extend self\n  def start = @x = 1\n  def v = @x\nend\n", "Reads.start; Reads.v", "Reads@x"],
  ["R2 extend self, body writes", "module Reads\n  extend self\n  @x = \"s\"\n  def start = @x = 1\n  def v = @x\nend\n", "Reads.v", "Reads@x"],
  ["R3 extended class, body writes", RD + "class Crate\n  extend Reads\n  @x = \"s\"\nend\n", "Crate.v", "Reads@x"],
  ["R4 extended class, singleton def writes", RD + "class Crate\n  extend Reads\n  def self.poke = @x = \"s\"\nend\n", "Crate.poke; Crate.v", "Reads@x"],
  ["R5 extended class, class << self writes", RD + "class Crate\n  extend Reads\n  class << self\n    def poke = @x = \"s\"\n  end\nend\n", "Crate.poke; Crate.v", "Reads@x"],
  ["R6 class << self include", RD + "class Crate\n  class << self\n    include Reads\n    def poke = @x = \"s\"\n  end\nend\n", "Crate.poke; Crate.v", "Reads@x"],
  ["R7 module_function", "module Reads\n  module_function\n  def start = @x = 1\n  def v = @x\n  @x = \"s\"\nend\n", "Reads.v", "Reads#v"],
  ["R8 two hosts with two types", RD + "class Crate\n  include Reads\n  def poke = @x = \"s\"\nend\n", "c = Crate.new; c.poke; c.v", "Reads@x"],
  ["R9 a subclass of a host writes", RD + "class Lid < Tin\n  def poke = @x = \"s\"\nend\n", "c = Lid.new; c.poke; c.v", "Reads@x"],
  ["R10 extended onto an object", RD + "class Crate\n  def initialize = @x = \"s\"\nend\nclass Box\n  def open(c) = c.extend(Reads)\nend\n", "c = Crate.new; Box.new.open(c); c.v", "Reads@x"],
  ["R11 extended through a module that includes it", RD + "module Mid\n  include Reads\nend\nclass Crate\n  def initialize = @x = \"s\"\nend\nclass Box\n  def open(c) = c.extend(Mid)\nend\n", "c = Crate.new; Box.new.open(c); c.v", "Reads@x"],
  ["R12 another module extended on the same module object", RD + "module Pokes\n  def poke = @x = \"s\"\nend\nclass Can\n  include Pokes\nend\nclass Crate\n  extend Reads\n  extend Pokes\nend\n", "Crate.poke; Crate.v", "Reads@x"],
  ["R13 instance_variable_set by a module on a module object", "module Reads\n  extend self\n  extend Keeps rescue nil\n  def start = @x = 1\n  def v = @x\nend\nmodule Keeps\n#{SET}end\nclass Box\n  include Keeps\nend\nclass Tin\n  include Reads\nend\nmodule Reads\n  extend Keeps\nend\n", "Reads.store(:x, \"s\"); Reads.v", "Reads@x"],
  ["R14 the same with no rescue", "module Keeps\n#{SET}end\nclass Box\n  include Keeps\nend\nmodule Reads\n  extend self\n  extend Keeps\n  def start = @x = 1\n  def v = @x\nend\nclass Tin\n  include Reads\nend\n", "Reads.store(:x, \"s\"); Reads.v", "Reads@x"],
  ["R15 host by singleton_class.include", RD + "class Crate\n  singleton_class.include(Reads)\n  @x = \"s\"\nend\n", "Crate.v", "Reads@x"],
  ["R16 host by a transitive bind", RD + "module Mid\n  include Reads\nend\nclass Crate\n  def initialize = @x = \"s\"\nend\nclass Box\n  def read(c) = Mid.instance_method(:v).bind_call(c)\nend\n", "Box.new.read(Crate.new)", "Reads@x"],
]
