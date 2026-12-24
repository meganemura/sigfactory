# A module's or Object's own method may stand behind one of a library's class, a
# module may come ahead by an include that ran first, and Singleton gives class
# methods to what includes it.
CASES = [
  ["object reopened", "class Object\n  def size = :shown\n  def label = size\nend\n", "[1].label", "Object#label"],
  ["kernel reopened", "module Kernel\n  def size = :shown\n  def label = size\nend\n", "[1].label", "Kernel#label"],
  ["object control", "class Object\n  def zork = :shown\n  def label = zork\nend\n", "[1].label", "Object#label"],
  ["module on Object", "module Shown\n  def size = :shown\n  def label = size\nend\nclass Object\n  include Shown\nend\n", "[1].label", "Shown#label"],
  ["include below first", "module M\n  def title = \"t\"\nend\nclass C\n  def title = 1\n  def two = title\nend\nclass D < C\nend\nD.include(M)\nclass C\n  include M\nend\n", "D.new.two", "C#two"],
  ["Singleton below", "require \"singleton\"\nclass A\n  def self.instance = 1\n  def self.label = instance\nend\nclass B < A\n  include Singleton\nend\n", "B.label", "A.label"],
  ["Singleton below, another name", "require \"singleton\"\nclass A\n  def self.other = 1\n  def self.label = other\nend\nclass B < A\n  include Singleton\nend\n", "B.label", "A.label"],
].freeze
