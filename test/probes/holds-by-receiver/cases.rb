# frozen_string_literal: true

# A body that may answer a call counts only where the object of the call can
# run it: a member of a struct that no constant names, and a method of a module
# that a singleton class takes in.
BOX = "class Box\n  def label = to_s\n  def size = 1\nend\n"
CALLS = "class Q\n  def go(box) = box.to_s\n  def run = go(%s)\nend\n"
MARK = "module Mark\n  def make = :s\nend\n"
row = ->(name, text, expr, method = "Q#go") { [name, text, expr, method] }
CASES = [
  row.("control: a struct beside the class", "#{BOX}ROWS = [Struct.new(:to_s).new(1)]\n", "Box.new.label", "Box#label"),
  row.("control: a struct beside a class that a call is handed", "#{BOX}ROWS = [Struct.new(:to_s).new(1)]\n#{CALLS % "Box.new"}", "Q.new.run"),
  row.("a struct that a call is handed", "#{BOX}#{CALLS % "Struct.new(:to_s).new(1)"}", "Q.new.run"),
  row.("a struct or the class", "#{BOX}class Q\n  def go(box) = box.to_s\n  def run = go(Box.new)\n  def set = go(Struct.new(:to_s).new(1))\nend\n", "Q.new.set"),
  row.("a struct below the class", "#{BOX}Box2 = Struct.new(:to_s)\nclass Box3 < Box2\n  def label = to_s\nend\n", "Box3.new(1).label", "Box3#label"),
  row.("a class below a struct in place", "class Row < Struct.new(:to_s)\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("a class below one that a call gives", "def pick = Struct.new(:to_s)\nclass Row < pick\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("a class below one that a local holds", "row = Struct.new(:to_s)\nROW = row\nclass Row < ROW\n  def label = to_s\nend\n", "Row.new(1).label", "Row#label"),
  row.("a struct that takes a module", "module Shown\n  def label = to_s\nend\nROWS = [Struct.new(:to_s) { include Shown }.new(1)]\n", "ROWS[0].label", "Shown#label"),
  row.("a struct that takes a module later", "module Shown\n  def label = to_s\nend\nrow = Struct.new(:to_s)\nrow.include(Shown)\nROWS = [row.new(1)]\n", "ROWS[0].label", "Shown#label"),
  row.("a struct whose object takes a module", "module Shown\n  def label = to_s\nend\nROWS = [Struct.new(:to_s).new(1)]\nROWS[0].extend(Shown)\n", "ROWS[0].label", "Shown#label"),
  row.("a struct with a method of Object", "class Object\n  def label = to_s\nend\nROWS = [Struct.new(:to_s).new(1)]\n", "ROWS[0].label", "Object#label"),
  row.("a struct with a method of Kernel", "module Kernel\n  def label = to_s\nend\nROWS = [Struct.new(:to_s).new(1)]\n", "ROWS[0].label", "Kernel#label"),
  row.("a struct with a method of Struct", "class Struct\n  def label = to_s\nend\nROWS = [Struct.new(:to_s).new(1)]\n", "ROWS[0].label", "Struct#label"),
  row.("a struct with a method of Enumerable", "module Enumerable\n  def label = first.to_s\nend\nROWS = [Struct.new(:first).new(nil)]\nclass NilClass\n  def to_s = 1\nend\n", "ROWS[0].label", "Enumerable#label"),
  row.("a data with a method of Data", "class Data\n  def label = to_s\nend\nROWS = [Data.define(:to_s).new(to_s: 1)]\n", "ROWS[0].label", "Data#label"),
  row.("a struct whose block defines the name", "class Object\n  def label = to_s\nend\nROWS = [Struct.new(:id) { def to_s = 1 }.new(1)]\n", "ROWS[0].label", "Object#label"),
  row.("a struct whose block defines the name, a def at the top", "def label = to_s\nROWS = [Struct.new(:id) { def to_s = 1 }.new(1)]\n", "ROWS[0].send(:label)", "Object#label"),
  row.("a struct whose block defines the name, Struct", "class Struct\n  def label = to_s\nend\nROWS = [Struct.new(:id) { def to_s = 1 }.new(1)]\n", "ROWS[0].label", "Struct#label"),
  row.("a struct answers in a block that moves self", "class Q\n  def go = Struct.new(:to_s).new(1).instance_eval { to_s }\nend\n", "Q.new.go"),
  row.("control: a prepend with another name", "#{MARK}class Box\n  def self.name2 = name.to_s\nend\nBox.singleton_class.prepend(Mark)\n", "Box.name2", "Box.name2"),
  row.("a prepend with the name", "module Mark\n  def make = :s\nend\nclass Box\n  def self.make = 1\n  def self.go = make\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend of a library's method", "module Mark\n  def name = :s\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend of a module that holds the name", "module Deep\n  def name = :s\nend\nmodule Mark\n  include Deep\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend of a module that gets the name later", "module Mark\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\nMark.define_method(:name) { :s }\n", "Box.go", "Box.go"),
  row.("a prepend of a module that gets the name from a list", "NAMES = %i[name]\nmodule Mark\n  NAMES.each { |each| define_method(each) { :s } }\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend of a module that another file fills", "module Mark\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\n[Mark].each { |each| each.module_eval(\"def name = :s\") }\n", "Box.go", "Box.go"),
  row.("a prepend whose hook defines the name", "module Mark\n  def self.prepended(base) = base.define_method(:name) { :s }\nend\nclass Box\n  def self.go = name\nend\nBox.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend on a constant that holds another", "module Mark\n  def name = :s\nend\nclass Box\n  def self.go = name\nend\nTop = Box\nTop.singleton_class.prepend(Mark)\n", "Box.go", "Box.go"),
  row.("a prepend on the singleton class of self", "module Mark\n  def name = :s\nend\nclass Box\n  def self.go = name\n  singleton_class.prepend(Mark)\nend\n", "Box.go", "Box.go"),
  row.("a prepend of a module in the class", "module Mark\nend\nclass Box\n  module Mark\n    def name = :s\n  end\n  def self.go = name\n  singleton_class.prepend(Mark)\nend\n", "Box.go", "Box.go"),
  row.("a prepend above a class", "module Mark\n  def name = :s\nend\nclass Top\nend\nclass Box < Top\n  def self.go = name\nend\nTop.singleton_class.prepend(Mark)\n", "Box.go", "Box.go")
]
