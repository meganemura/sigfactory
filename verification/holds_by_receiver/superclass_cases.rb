# frozen_string_literal: true

# A class whose superclass the text does not name (sup), which may stand below a
# struct that answers the name, and a call on a value of type Class (any class),
# where any class of the project may answer.

r = ->(name, text, expr, method) { [name, text, expr, method] }
S = "Struct.new(:to_s)"
low = "  def label = to_s\nend\n"
CASES = [
  r.("sup: a list by first", "ROWS = [#{S}]\nclass Row < ROWS.first\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: a hash", "ROWS = { a: #{S} }\nclass Row < ROWS[:a]\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: a global", "$row = #{S}\nclass Row < $row\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: parentheses", "class Row < (#{S})\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: a condition", "class Row < (true ? #{S} : Object)\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: a chain", "class Row < #{S}.itself\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: tap", "class Row < #{S}.tap { |x| x }\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: a local", "row = #{S}\nclass Row < row\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: below one in a list", "ROWS = [#{S}]\nclass Row < ROWS[0]\nend\nclass Low < Row\n#{low}", "Low.new(1).label", "Low#label"),
  r.("sup: const_get", "Kit = #{S}\nclass Row < Object.const_get(:Kit)\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: an own method's bracket", "module Kit\n  def self.[](x) = Struct.new(x)\nend\nclass Row < Kit[:to_s]\n#{low}", "Row.new(1).label", "Row#label"),
  r.("sup: made where, two files of one list", "ROWS = []\nROWS << #{S}\nclass Row < ROWS[0]\n#{low}", "Row.new(1).label", "Row#label"),
  r.("any class: a method of Class, a class method", "class Class\n  def label = name\nend\nclass Box\n  def self.name = :s\nend\n", "Box.label", "Class#label"),
  r.("any class: Kernel, a class method", "module Kernel\n  def label = self.class.name\nend\nclass Box\n  def self.name = :s\nend\n", "Box.new.label", "Kernel#label"),
  r.("any class: a method of Class, control", "class Class\n  def label = name\nend\nclass Box\nend\n", "Box.label", "Class#label"),
  r.("any class: Comparable, a class method", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\n", "Box.new.label", "Shown#label"),
].freeze
