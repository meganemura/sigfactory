# frozen_string_literal: true

# A module of the text put into a class or an object after the class was made,
# in plain projects, for bin/probe with inference on. The def that is asked is
# the one the module stands ahead of.
base = "module Extra\n  def size = \"m\"\nend\nclass Box\n  def size = 1\nend\nclass Sub < Box\nend\n"
CASES = [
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
