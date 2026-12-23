# frozen_string_literal: true

# A module of the text put into a class or an object after the class was made,
# in plain projects, for bin/probe with inference on. The def that is asked is
# the one the module stands ahead of.
base = "module Extra\n  def size = \"m\"\nend\nclass Box\n  def size = 1\nend\nclass Sub < Box\nend\n"
under = "class Base\n  def way = 1\nend\nclass Crate < Base\n  def go = way\nend\nmodule Extra\n  def way = :odd\nend\n"
CASES = [
  # A class the text names: Redefined and the signatures read these.
  ["include on a named class", "#{under}Crate.include(Extra)\n", "Crate.new.go", "Crate#go"],
  ["include on a named class, the method itself", "#{under}Crate.include(Extra)\n", "Crate.new.way", "Base#way"],
  ["prepend on a named class", "#{under}Crate.prepend(Extra)\n", "Crate.new.go", "Crate#go"],
  ["prepend on the base", "#{under}Base.prepend(Extra)\n", "Crate.new.go", "Crate#go"],
  ["prepend on the base, itself", "#{under}Base.prepend(Extra)\n", "Base.new.way", "Base#way"],
  ["include in the body", "#{under}class Crate\n  include Extra\nend\n", "Crate.new.go", "Crate#go"],
  ["include in the body, in a def called later", "#{under}class Crate\n  def self.on = include(Extra)\nend\nCrate.on\n", "Crate.new.go", "Crate#go"],
  ["include on self", "#{under}class Crate\n  self.include Extra\nend\n", "Crate.new.go", "Crate#go"],
  ["extend on a named class", "class Base\n  def self.way = 1\nend\nclass Crate < Base\n  def self.go = way\nend\nmodule Extra\n  def way = :odd\nend\nCrate.extend(Extra)\n", "Crate.go", "Crate.go"],
  ["another name of the class", "#{under}Other = Crate\nOther.include(Extra)\n", "Crate.new.go", "Crate#go"],
  ["another name, inside a def", "#{under}class K\n  def self.on\n    Crate.include(Extra)\n  end\nend\nK.on\n", "Crate.new.go", "Crate#go"],
  ["through a module of a module", "#{under}module Outer\nend\nOuter.include(Extra)\nCrate.include(Outer)\n", "Crate.new.go", "Crate#go"],
  ["extend on an object", "#{under}OBJ = Crate.new\nOBJ.extend(Extra)\n", "OBJ.go", "Crate#go"],
  ["prepend where a def runs", "#{under}def on = Crate.prepend(Extra)\non\n", "Crate.new.go", "Crate#go"],
  ["row extend in a def", "#{base}class Use\n  def dress(row) = row.extend(Extra)\nend\n", "Use.new.dress(Box.new).size", "Box#size"],
  ["Box.new.extend", "#{base}class Use\n  def go = Box.new.extend(Extra)\nend\n", "Use.new.go.size", "Box#size"],
  ["local extend", "#{base}class Use\n  def go\n    row = Box.new\n    row.extend(Extra)\n    row\n  end\nend\n", "Use.new.go.size", "Box#size"],
  ["self extend", "#{base}class Box\n  def dress = extend(Extra)\nend\n", "Box.new.dress.size", "Box#size"],
  ["Sub.include", "#{base}Sub.include(Extra)\n", "Sub.new.size", "Box#size"],
  ["class Sub include", "#{base}class Sub\n  include Extra\nend\n", "Sub.new.size", "Box#size"],
  ["Sub.include in a def", "#{base}class Use\n  def go = Sub.include(Extra)\nend\n", "(Use.new.go; Sub.new.size)", "Box#size"],
  ["kind.include in a def", "#{base}class Use\n  def go(kind) = kind.include(Extra)\nend\n", "(Use.new.go(Sub); Sub.new.size)", "Box#size"],
  ["kind.prepend in a def", "#{base}class Use\n  def go(kind) = kind.prepend(Extra)\nend\n", "(Use.new.go(Sub); Sub.new.size)", "Box#size"],
  ["singleton def on an object", "#{base}class Use\n  def go(row)\n    def row.size = \"m\"\n    row\n  end\nend\n", "Use.new.go(Box.new).size", "Box#size"],
  ["class << row", "#{base}class Use\n  def go(row)\n    class << row\n      def size = \"m\"\n    end\n    row\n  end\nend\n", "Use.new.go(Box.new).size", "Box#size"],
  ["class << row, include", "#{base}class Use\n  def go(row)\n    class << row\n      include Extra\n    end\n    row\n  end\nend\n", "Use.new.go(Box.new).size", "Box#size"],
  ["row.singleton_class.include", "#{base}class Use\n  def go(row)\n    row.singleton_class.include(Extra)\n    row\n  end\nend\n", "Use.new.go(Box.new).size", "Box#size"],
].freeze
