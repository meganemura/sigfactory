# [name, source, run-time expression, target]: the type written for the target must hold the value.
# instance_variable_set on self by a computed name, in a class or a module, with SIGFACTORY_WRITE_REACH=1. The controls, first, must keep a type.
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\nend\n"
SET = "  def store(n, v) = instance_variable_set(\"@\#{n}\", v)\n"
MO = "module Keeps\n#{SET}end\n"
EX = "c = Crate.new; c.store(:x, \"s\"); c.v"
CASES = [
  ["N0 control a class apart", CR + "class Box\n#{SET}end\n", "Box.new.store(:x, \"s\"); Crate.new.v", "Crate@x"],
  ["N0b control a module of another class", CR + MO + "class Box\n  include Keeps\nend\n", "Box.new.store(:x, \"s\"); Crate.new.v", "Crate@x"],
  ["N0c a module that extends itself, whose hosts no text shows", CR + "module Keeps\n  extend self\n#{SET}end\n", "Keeps.store(:x, \"s\"); Crate.new.v", "Crate@x"],
  ["N1 the class itself", CR + "class Crate\n#{SET}end\n", EX, "Crate@x"],
  ["N2 a superclass", "class Base\n#{SET}end\nclass Crate < Base\n  def initialize = @x = 1\n  def v = @x\nend\n", EX, "Crate@x"],
  ["N3 a subclass", CR + "class Lid < Crate\n#{SET}end\n", "c = Lid.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N4 a module included", CR + MO + "class Crate\n  include Keeps\nend\n", EX, "Crate@x"],
  ["N5 a module included from outside", CR + MO + "Crate.include(Keeps)\n", EX, "Crate@x"],
  ["N6 a module by send", CR + MO + "Crate.send(:include, Keeps)\n", EX, "Crate@x"],
  ["N7 a module by a computed name", CR + MO + "Crate.include(Object.const_get(\"Ke\" + \"eps\"))\n", EX, "Crate@x"],
  ["N8 extend on an object", CR + MO + "class Box\n  def open(c) = c.extend(Keeps)\nend\n", "c = Crate.new; Box.new.open(c); c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N9 a module through a module", CR + MO + "module More\n  include Keeps\nend\nclass Crate\n  include More\nend\n", EX, "Crate@x"],
  ["N10 a module's method bound", CR + MO + "class Box\n  def open(c) = Keeps.instance_method(:store).bind_call(c, :x, \"s\")\nend\n", "c = Crate.new; Box.new.open(c); c.v", "Crate@x"],
  ["N11 a module's method moved by define_method", CR + MO + "Crate.define_method(:store, Keeps.instance_method(:store))\n", EX, "Crate@x"],
  ["N12 a module included in Object", CR + MO + "Object.include(Keeps)\n", EX, "Crate@x"],
  ["N13 a module in Kernel", CR + MO + "module Kernel\n  include Keeps\nend\n", EX, "Crate@x"],
  ["N14 the reader in a module, a host has the writer", "module Reads\n  def v = @x\n  def start = @x = 1\nend\nclass Crate\n  include Reads\n#{SET}end\n", "c = Crate.new; c.start; c.store(:x, \"s\"); c.v", "Reads@x"],
  ["N15 the reader in a module, a subclass of a host has the writer", "module Reads\n  def v = @x\n  def start = @x = 1\nend\nclass Crate\n  include Reads\nend\nclass Lid < Crate\n#{SET}end\n", "c = Lid.new; c.start; c.store(:x, \"s\"); c.v", "Reads@x"],
  ["N16 the class under a second name", CR + "Box = Crate\nclass Box\n#{SET}end\n", EX, "Crate@x"],
  ["N17 a class made by Class.new under the class", CR + "Lid = Class.new(Crate)\nclass Lid\n#{SET}end\n", "c = Lid.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N18 a class whose superclass is computed", CR + "class Lid < Object.const_get(\"Cra\" + \"te\")\n#{SET}end\n", "c = Lid.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N19 a nested statement with an outer name", CR + "module Yard\n  class ::Crate\n  #{SET}  end\nend\n", EX, "Crate@x"],
  ["N20 instance_variable_set that sends on", CR + "class Box\n  def initialize(c) = @c = c\n  def instance_variable_set(n, v) = @c.instance_variable_set(n, v)\n#{SET}end\n", "c = Crate.new; Box.new(c).store(:x, \"s\"); c.v", "Crate@x"],
  ["N21 on self in a block of instance_exec", CR + "class Box\n  def fill(c, n) = c.instance_exec { instance_variable_set(\"@\#{n}\", \"s\") }\nend\n", "c = Crate.new; Box.new.fill(c, :x); c.v", "Crate@x"],
  ["N22 a def in a class method's body", CR + "class Box\n  def self.arm(k)\n    k.class_eval do\n      def store(n, v) = instance_variable_set(\"@\#{n}\", v)\n    end\n  end\nend\nBox.arm(Crate)\n", EX, "Crate@x"],
  ["N23 a def in a def of another class", CR + "class Box\n  def arm\n    Crate.class_eval { def store(n, v) = instance_variable_set(\"@\#{n}\", v) }\n  end\nend\nBox.new.arm\n", EX, "Crate@x"],
  ["N24 a module by extend in singleton class", CR + MO + "class Box\n  def open(c) = c.singleton_class.include(Keeps)\nend\n", "c = Crate.new; Box.new.open(c); c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N25 a module through included hook", CR + MO + "module More\n  def self.included(k) = k.include(Keeps)\nend\nclass Crate\n  include More\nend\n", EX, "Crate@x"],
  ["N26 a module under a second name", CR + MO + "Other = Keeps\nclass Crate\n  include Other\nend\n", EX, "Crate@x"],
  ["N27 a module by &:include", CR + MO + "[Crate].each { |k| k.public_send(\"inc\" + \"lude\", Keeps) }\n", EX, "Crate@x"],
  ["N28 a refinement imports the module", CR + MO + "module Fine\n  refine Crate do\n    import_methods Keeps\n  end\nend\nusing Fine\nclass Box\n  def open(c) = c.store(:x, \"s\")\nend\n", "c = Crate.new; Box.new.open(c); c.v", "Crate@x"],
  ["N29 a delegating dup", CR + MO + "class Lid < Crate\n  include Keeps\nend\n", "c = Lid.new; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["N30 a module added by append_features", CR + MO + "Keeps.send(:append_features, Crate)\n", EX, "Crate@x"],
  ["N31 the module with prepend", CR + MO + "class Crate\n  prepend Keeps\nend\n", EX, "Crate@x"],
  ["N32 the class in a nested module of the same short name", CR + "module Yard\n  class Crate\n  #{SET}  end\nend\nclass Lid < Yard::Crate\nend\nclass Tin < Crate\nend\n", "Lid.new.store(:x, \"s\"); Tin.new.v", "Crate@x"],
]
