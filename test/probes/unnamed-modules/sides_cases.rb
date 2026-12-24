# More ways to mix such a module in, on either side of a class.
ROW = "class Row\n  def title = 1\n  def go = title\n  def self.name_of = 1\n  def self.say = name_of\nend\n"
CASES = [
  ["extend a method's module below", "#{ROW}module Kit\n  def self.has = Module.new { def name_of = :odd }\nend\nclass Q < Row\n  extend Kit.has\nend\n", "Q.say", "Row.say"],
  ["class << self include", "#{ROW}module Kit\n  def self.has = Module.new { def name_of = :odd }\nend\nclass Q < Row\n  class << self\n    include Kit.has\n  end\nend\n", "Q.say", "Row.say"],
  ["a computed name", "#{ROW}module Kit\n  def self.has(n) = Module.new { define_method(n) { :odd } }\nend\nclass Q < Row\n  include Kit.has(:title)\nend\n", "Q.new.go", "Row#go"],
  ["a list of them", "#{ROW}M = [Module.new { def title = :odd }]\nclass Q < Row\n  include(*M)\nend\n", "Q.new.go", "Row#go"],
  ["a class block", "#{ROW}module Kit\n  def self.has = Module.new { def title = :odd }\nend\nQ = Class.new(Row) { include Kit.has }\n", "Q.new.go", "Row#go"],
  ["outside, include", "#{ROW}module Kit\n  def self.has = Module.new { def title = :odd }\nend\nclass Q < Row\nend\nQ.include(Kit.has)\n", "Q.new.go", "Row#go"],
  ["control: nobody mixes a value", "#{ROW}module Kit\n  def self.has = Module.new { def title = :odd }\nend\nclass Q < Row\nend\n", "Q.new.go", "Row#go"],
  ["prepend itself", "#{ROW}module Kit\n  def self.has = Module.new { def title = :odd }\nend\nclass Row\n  prepend Kit.has\nend\n", "Row.new.go", "Row#go"],
  ["module from new with a block given", "#{ROW}module Kit\n  def self.has(&b) = Module.new(&b)\nend\nclass Q < Row\n  include(Kit.has { def title = :odd })\nend\n", "Q.new.go", "Row#go"],
  ["a class inside", "#{ROW}class Mod < Module\n  def initialize(n) = define_method(n) { :odd }\nend\nclass Q < Row\n  include Mod.new(:title)\nend\n", "Q.new.go", "Row#go"],
].freeze
