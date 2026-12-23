# A list that a class keeps and that grows after the write.
CASES = [
  ["L1 of an object, control", "class Box\n  def v = @x ||= [1]\nend\n", "Box.new.v", "Box#v"],
  ["L2 of an object, grows in a def", "class Box\n  def v = @x ||= [1]\n  def add(w) = v << w\nend\n", "b = Box.new; b.add(\"s\"); b.v", "Box#v"],
  ["L3 of a class, grows in a def by the variable", "class Crate\n  def self.v = @x ||= [1]\n  def self.add(w) = @x << w\nend\n", "Crate.v; Crate.add(\"s\"); Crate.v", "Crate.v"],
  ["L4 of a class, grows in a def", "class Crate\n  def self.v = @x ||= [1]\n  def self.add(w) = v << w\nend\n", "Crate.add(\"s\"); Crate.v", "Crate.v"],
  ["L5 of a class, a hash", "class Crate\n  def self.v = @x ||= { a: 1 }\n  def self.add(w) = v.store(:b, w)\nend\n", "Crate.add(\"s\"); Crate.v", "Crate.v"],
  ["L6 of a class, a registry", "class Crate\n  def self.v = @x ||= []\n  def self.add(w) = v << w\nend\n", "Crate.add(\"s\"); Crate.v", "Crate.v"],
  ["K1 a class under Module, control", "class Kind < Module\n  def start = @x = 1\n  def v = @x\nend\n", "k = Kind.new; k.start; k.v", "Kind#v"],
  ["K2 its object writes in a def on it", "class Kind < Module\n  def start = @x = 1\n  def v = @x\nend\nBOX = Kind.new\ndef BOX.keep = @x = \"s\"\n", "BOX.keep; BOX.v", "Kind#v"],
  ["K3 an object of a plain class, a def on it", "class Kind\n  def start = @x = 1\n  def v = @x\nend\nBOX = Kind.new\ndef BOX.keep = @x = \"s\"\n", "BOX.keep; BOX.v", "Kind#v"],
  ["C4 a module's writer on one object, in the text", "module Wr\n  attr_writer :x\nend\nclass Box\n  def initialize = @x = 1\n  def v = @x\nend\nclass Go\n  def self.go = Box.new.extend(Wr).tap { |b| b.x = \"s\" }\nend\n", "Go.go.v", "Box#v"],
].freeze
