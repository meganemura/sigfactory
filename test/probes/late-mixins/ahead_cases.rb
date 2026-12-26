# frozen_string_literal: true

# A module that Object or a class no text names takes. The class's own methods
# stand ahead of the module's, so they answer what the module's methods ask of
# self.
LOUD = "module Loud\n  def title = 1\n  def read = title\nend\n"
CRATE = "class Crate\n  def title = [1]\nend\n"
one = ->(line) { "#{LOUD}#{CRATE}#{line}\n" }
READ = "Crate.new.read"
CASES = [
  ["LA1 Object.include", one.("Object.include Loud"), READ, "Loud#read"],
  ["LA2 an open Object", one.("class Object\n  include Loud\nend"), READ, "Loud#read"],
  ["LA3 at the top", one.("include Loud"), READ, "Loud#read"],
  ["LA4 a send to Object", one.("Object.send(:include, Loud)"), READ, "Loud#read"],
  ["LA5 an open Kernel", one.("module Kernel\n  include Loud\nend\nclass Object\n  include Kernel\nend"), "Crate.new.title", "Loud#title"],
  ["LA6 a parameter", one.("module Tool\n  def self.on(klass) = klass.include(Loud)\nend\nTool.on(Crate)"), READ, "Loud#read"],
  ["LA7 a list", one.("[Crate].each { |klass| klass.include Loud }"), READ, "Loud#read"],
  ["LA8 self.class", "#{LOUD}class Crate\n  def initialize = self.class.include(Loud)\n  def title = [1]\nend\n", READ, "Loud#read"],
  ["LA9 an attribute", "#{LOUD}class Crate\n  attr_reader :title\n  def initialize = @title = [1]\nend\n[Crate].each { |klass| klass.include Loud }\n", READ, "Loud#read"],
  ["LA10 the class's own object", "#{LOUD}class Crate\n  def self.title = [1]\nend\n[Crate].each { |klass| klass.extend Loud }\n", "Crate.read", "Loud#read"],
  ["LA11 a class object of Object's module", "#{LOUD}class Crate\n  def self.title = [1]\nend\nObject.include Loud\n", "Crate.read", "Loud#read"],
  ["LA12 a struct's member", "#{LOUD}Crate = Struct.new(:title)\n[Crate].each { |klass| klass.include Loud }\n", "Crate.new([1]).read", "Loud#read"],
  ["LA13 define_method", "#{LOUD}class Crate\n  define_method(:title) { [1] }\nend\n[Crate].each { |klass| klass.include Loud }\n", READ, "Loud#read"],
  ["LA14 right, a class that has no such method", "#{LOUD}class Crate; end\n[Crate].each { |klass| klass.include Loud }\n", READ, "Loud#read"]
].freeze
