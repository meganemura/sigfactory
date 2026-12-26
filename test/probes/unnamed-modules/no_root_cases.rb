# A class whose superclass no text settles may stand below any class, so what it
# answers counts there.
ROW = "class Row\n  def title = 1\n  def go = title\n  def code = hash\nend\n"
KIT = "module Kit\n  def self.has = Module.new { def title = :odd; def hash = :odd }\nend\n"
CASES = [
  ["own hash, no root", "#{ROW}class Q < [Row].first\n  def hash = :odd\nend\n", "Q.new.code", "Row#code"],
  ["named module, no root", "#{ROW}module Odd\n  def hash = :odd\nend\nclass Q < [Row].first\n  include Odd\nend\n", "Q.new.code", "Row#code"],
  ["title, no root", "#{ROW}#{KIT}class Q < [Row].first\n  include Kit.has\nend\n", "Q.new.go", "Row#go"],
  ["hash, extend outside", "#{ROW}#{KIT}class Q < [Row].first\nend\nQ.include(Kit.has)\n", "Q.new.code", "Row#code"],
].freeze
