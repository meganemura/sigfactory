# One last name in several namespaces: which class or module a written name opens or mixes in.
SET = "  def store(n, v) = instance_variable_set(\"@\#{n}\", v)\n"
CR = "class Crate\n  def initialize = @x = 1\n  def v = @x\nend\n"
CK = "class Crate\n  def self.start = @x = 1\n  def self.v = @x\nend\n"
EX = "c = Crate.new; c.store(:x, \"s\"); c.v"
LX = "c = Yard::Lid.new; c.store(:x, \"s\"); c.v"
CASES = [
  ["L0 control nested class with a top superclass", CR + "class Base\nend\nmodule Yard\n  class Lid < Base\n  #{SET}  end\nend\n", "Crate.new.v", "Crate@x"],
  ["L1 superclass is a constant write in the nesting", CR + "class Base\nend\nmodule Yard\n  Base = ::Crate\n  class Lid < Base\n  #{SET}  end\nend\n", LX, "Crate@x"],
  ["L2 superclass from the superclass of the nesting", CR + "class Base\nend\nclass Shed\n  class Base < ::Crate\n  end\nend\nclass Yard < Shed\n  class Lid < Base\n  #{SET}  end\nend\n", LX, "Crate@x"],
  ["L3 the same with a plain write", CR + "class Base\nend\nclass Shed\n  class Base < ::Crate\n  end\nend\nclass Yard < Shed\n  class Lid < Base\n    def store(n, v) = @x = v.to_s\n  end\nend\n", LX, "Crate@x"],
  ["L4 superclass from a module the nesting includes", CR + "class Base\nend\nmodule Shed\n  class Base < ::Crate\n  end\nend\nmodule Yard\n  include Shed\n  class Lid < Base\n  #{SET}  end\nend\n", LX, "Crate@x"],
  ["L5 include resolves through the superclass of the nesting", CR + "module Keeps\nend\nclass Shed\n  module Keeps\n  #{SET}  end\nend\nclass Tin\n  include Shed::Keeps\nend\nclass Yard < Shed\n  class Lid < ::Crate\n    include Keeps\n  end\nend\n", LX, "Crate@x"],
  ["L6 const_set second name in a module", CR + "module Yard\nend\nYard.const_set(:Crate, Crate)\nmodule Yard\n  class Crate\n  #{SET}  end\nend\n", EX, "Crate@x"],
  ["L7 const_set computed", CR + "module Yard\nend\nYard.const_set([\"Cra\", \"te\"].join, Crate)\nmodule Yard\n  class Crate\n  #{SET}  end\nend\n", EX, "Crate@x"],
  ["L8 second name by a rescue", CR + "module Yard\n  begin\n    raise \"a\"\n  rescue => @e\n  end\n  Crate, Lid = ::Crate, 1\nend\nmodule Yard\n  class Crate\n  #{SET}  end\nend\n", EX, "Crate@x"],
  ["L9 superclass by const_set", CR + "class Base\nend\nmodule Yard\n  const_set(:Base, ::Crate)\n  class Lid < Base\n  #{SET}  end\nend\n", LX, "Crate@x"],
  ["E0 control Enumerable module elsewhere", CR + "module Keeps\n#{SET}end\nclass Tin\n  include Keeps\nend\nclass Bag\n  include Enumerable\nend\n", "Crate.new.v", "Crate@x"],
  ["E1 a def in Enumerable, class below Array", "module Enumerable\n#{SET}end\nclass Bag\n  include Enumerable\n  def each = yield(1)\nend\nclass Crate < Array\n  def initialize\n    super\n    @x = 1\n  end\n  def v = @x\nend\n", EX, "Crate@x"],
  ["E1b control class below Array", "module Keeps\n#{SET}end\nclass Bag\n  include Keeps\n  def each = yield(1)\nend\nclass Crate < Array\n  def initialize\n    super\n    @x = 1\n  end\n  def v = @x\nend\n", "Crate.new.v", "Crate@x"],
  ["E2 Enumerable includes the module", "module Keeps\n#{SET}end\nmodule Enumerable\n  include Keeps\nend\nclass Bag\n  include Enumerable\n  def each = yield(1)\nend\nclass Crate < Hash\n  def initialize\n    super\n    @x = 1\n  end\n  def v = @x\nend\n", EX, "Crate@x"],
  ["E3 Comparable, class below String", "module Comparable\n#{SET}end\nclass Bag\n  include Comparable\nend\nclass Crate < String\n  def initialize\n    super()\n    @x = 1\n  end\n  def v = @x\nend\n", EX, "Crate@x"],
  ["E4 Struct opened, Crate a Struct", "class Struct\n#{SET}end\nCrate = Struct.new(:a) do\n  def start = @x = 1\n  def v = @x\nend\n", "c = Crate.new(1); c.start; c.store(:x, \"s\"); c.v", "Crate#v"],
  ["E5 class below Struct.new", "class Struct\n#{SET}end\nclass Crate < Struct.new(:a)\n  def start = @x = 1\n  def v = @x\nend\n", "c = Crate.new(1); c.start; c.store(:x, \"s\"); c.v", "Crate@x"],
  ["K0 control class-level variable", CK, "Crate.start; Crate.v", "Crate.v"],
  ["K1 class-level, module extended", CK + "module Keeps\n#{SET}end\nclass Tin\n  include Keeps\nend\nclass Crate\n  extend Keeps\nend\n", "Crate.store(:x, \"s\"); Crate.v", "Crate.v"],
  ["K1b control the module not extended", CK + "module Keeps\n#{SET}end\nclass Tin\n  include Keeps\nend\n", "Crate.start; Crate.v", "Crate.v"],
  ["K2 class-level, def in Module", CK + "class Module\n#{SET}end\n", "Crate.store(:x, \"s\"); Crate.v", "Crate.v"],
  ["K3 class-level, def in Class", CK + "class Class\n#{SET}end\n", "Crate.store(:x, \"s\"); Crate.v", "Crate.v"],
  ["K4 class-level by a kept block in the body", CK + "class Crate\n  [1].each { @x = \"s\" }\nend\n", "Crate.v", "Crate.v"],
  ["K5 class-level by a subclass's body", CK + "class Lid < Crate\n  [1].each { @x = \"s\" }\nend\n", "Lid.v", "Crate.v"],
  ["K6 class-level by a class statement in a block", CK + "[1].each { class Crate; @x = \"s\"; end }\n", "Crate.v", "Crate.v"],
]
