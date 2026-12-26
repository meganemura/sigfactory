# A class below mixes in a module that no text names, which may give any name:
# the project's own, and a library's.
ROW = "class Row\n  def title = 1\n  def go = title\n  def code = hash\nend\n"
KIT = "module Kit\n  def self.has = Module.new { def title = :odd; def hash = :odd }\nend\n"
CASES = [
  ["include of a method's module below", "#{ROW}#{KIT}class Q < Row\n  include Kit.has\nend\n", "Q.new.go", "Row#go"],
  ["include of a method's module below, library", "#{ROW}#{KIT}class Q < Row\n  include Kit.has\nend\n", "Q.new.code", "Row#code"],
  ["include of a block's module below", "#{ROW}class Q < Row\n  include(Module.new { def title = :odd })\nend\n", "Q.new.go", "Row#go"],
  ["include of a list below", "#{ROW}module Odd\n  def title = :odd\nend\nclass Q < Row\n  include(*[Odd])\nend\n", "Q.new.go", "Row#go"],
  ["include of a constant that holds one below", "#{ROW}Odd = Module.new { def title = :odd; def hash = :odd }\nclass Q < Row\n  include Odd\nend\n", "Q.new.go", "Row#go"],
  ["include of a constant that holds one below, library", "#{ROW}Odd = Module.new { def title = :odd; def hash = :odd }\nclass Q < Row\n  include Odd\nend\n", "Q.new.code", "Row#code"],
  ["a class of a method's class below", "#{ROW}#{KIT}class Q < [Row].first\n  include Kit.has\nend\n", "Q.new.code", "Row#code"],
].freeze
