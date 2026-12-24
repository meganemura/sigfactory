# frozen_string_literal: true
BOX = "class C\n  def x = 1\nend\n"

# A method put on one object: it takes the place of a method of the object's
# class and of the modules there, and of no method of a class of the project
# where the object is a literal or a new object of Object or OpenStruct.
CASES = [
  ["L1 def on a list", "class Array\n  def x = 1\nend\ndef go\n  one = [1]\n  def one.x = 's'\n  one\nend\n", "go.x", "Array#x"],
  ["L2 define_singleton_method on a list", "class Array\n  def x = 1\nend\ndef go\n  one = [1]\n  one.define_singleton_method(:x) { 's' }\n  one\nend\n", "go.x", "Array#x"],
  ["L3 extend on a list", "module M\n  def x = 's'\nend\nclass Array\n  def x = 1\nend\ndef go\n  one = [1]\n  one.extend(M)\n  one\nend\n", "go.x", "Array#x"],
  ["L4 singleton class of a list", "class Array\n  def x = 1\nend\ndef go\n  one = [1]\n  class << one\n    def x = 's'\n  end\n  one\nend\n", "go.x", "Array#x"],
  ["L5 define_method on its singleton class", "class Array\n  def x = 1\nend\ndef go\n  one = [1]\n  one.singleton_class.define_method(:x) { 's' }\n  one\nend\n", "go.x", "Array#x"],
  ["L6 a module mixed into it", "module M\n  def x = 1\nend\nArray.include(M)\ndef go\n  one = [1]\n  def one.x = 's'\n  one\nend\n", "go.x", "M#x"],
  ["L7 a method of Enumerable", "module Enumerable\n  def x = 1\nend\ndef go\n  one = [1]\n  def one.x = 's'\n  one\nend\n", "go.x", "Enumerable#x"],
  ["L8 a class of the project, control", "#{BOX}def go\n  one = [1]\n  def one.x = 's'\n  one\nend\n", "C.new.x", "C#x"],
  ["O1 def on a new object, control", "#{BOX}def go\n  one = Object.new\n  def one.x = 's'\n  one\nend\ngo\n", "C.new.x", "C#x"],
  ["O2 def on an OpenStruct, control", "require \"ostruct\"\n#{BOX}def go\n  one = OpenStruct.new(name: \"a\")\n  def one.x = 's'\n  one\nend\ngo\n", "C.new.x", "C#x"],
  ["O3 a method of OpenStruct", "require \"ostruct\"\nclass OpenStruct\n  def x = 1\nend\ndef go\n  one = OpenStruct.new(name: \"a\")\n  def one.x = 's'\n  one\nend\n", "go.x", "OpenStruct#x"],
  ["O4 another new", "#{BOX}def OpenStruct.new(*) = C.new\ndef go\n  one = OpenStruct.new\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"],
  ["O5 new stubbed", "require \"ostruct\"\n#{BOX}OpenStruct.define_singleton_method(:new) { |*| C.new }\ndef go\n  one = OpenStruct.new\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"],
  ["O6 the class handed on", "require \"ostruct\"\n#{BOX}def swap(k) = k.define_singleton_method(:new) { |*| C.new }\nswap(OpenStruct)\ndef go\n  one = OpenStruct.new\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"],
  ["O7 another class of the name", "#{BOX}module Low\n  class OpenStruct < C\n  end\n  def self.go\n    one = OpenStruct.new\n    def one.x = 's'\n    one\n  end\nend\n", "Low.go.x", "C#x"],
  ["O8 written twice", "require \"ostruct\"\n#{BOX}def go(two)\n  one = OpenStruct.new\n  one = C.new if two\n  def one.x = 's'\n  one\nend\n", "go(true).x", "C#x"],
  ["O9 set through a binding", "require \"ostruct\"\n#{BOX}def swap(b) = b.local_variable_set(:one, C.new)\ndef go\n  one = OpenStruct.new\n  swap(binding)\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"],
  ["O10 through self", "require \"ostruct\"\n#{BOX}class OpenStruct\n  class << self\n    def new(*) = C.new\n  end\nend\ndef go\n  one = OpenStruct.new\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"],
  ["O11 written in a loop", "require \"ostruct\"\n#{BOX}def go\n  one = nil\n  [OpenStruct.new, C.new].each do |each|\n    one = each\n    def one.x = 's'\n  end\n  one\nend\n", "go.x", "C#x"],
  ["O12 Class's new", "require \"ostruct\"\n#{BOX}class Class\n  alias_method :old_new, :new\n  def new(*a) = self == OpenStruct ? C.old_new : old_new(*a)\nend\ndef go\n  one = OpenStruct.new\n  def one.x = 's'\n  one\nend\n", "go.x", "C#x"]
].freeze
