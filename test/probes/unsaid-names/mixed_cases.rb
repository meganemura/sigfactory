# frozen_string_literal: true

# A module with no name, or one that a constant or a call gives, mixed into the
# class: whose names it defines, the text of the class does not say.
M = "Module.new { def hash = \"a\" }"
G = "def get = hash"
CASES = [
  ["include Module.new", "class Q\n  include(#{M})\n  #{G}\nend\n", "Q.new.get"],
  ["prepend Module.new", "class Q\n  prepend(#{M})\n  #{G}\nend\n", "Q.new.get"],
  ["extend Module.new", "class Q\n  extend(#{M})\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["include const made", "Fields = #{M}\nclass Q\n  include Fields\n  #{G}\nend\n", "Q.new.get"],
  ["include const alias", "module A\n  def hash = \"a\"\nend\nFields = A\nclass Q\n  include Fields\n  #{G}\nend\n", "Q.new.get"],
  ["include const reused name", "module A\n  def hash = \"a\"\nend\nmodule Fields\nend\nObject.send(:remove_const, :Fields)\nFields = A\nclass Q\n  include Fields\n  #{G}\nend\n", "Q.new.get"],
  ["include a call", "module Fields\n  def self.for(x) = Module.new { define_method(x) { \"a\" } }\nend\nclass Q\n  include Fields.for(:hash)\n  #{G}\nend\n", "Q.new.get"],
  ["include a new of a Module subclass", "class Fields < Module\n  def initialize(x) = define_method(x) { \"a\" }\nend\nclass Q\n  include Fields.new(:hash)\n  #{G}\nend\n", "Q.new.get"],
  ["include index", "MODS = [#{M}]\nclass Q\n  include MODS[0]\n  #{G}\nend\n", "Q.new.get"],
  ["include splat", "MODS = [#{M}]\nclass Q\n  include(*MODS)\n  #{G}\nend\n", "Q.new.get"],
  ["include outside", "MODS = [#{M}]\nclass Q\n  #{G}\nend\nQ.include(MODS[0])\n", "Q.new.get"],
  ["include outside named", "module A\n  def hash = \"a\"\nend\nclass Q\n  #{G}\nend\nQ.include(A)\n", "Q.new.get"],
  ["send include outside named", "module A\n  def hash = \"a\"\nend\nclass Q\n  #{G}\nend\nQ.send(:include, A)\n", "Q.new.get"],
  ["include in included hook", "module A\n  def hash = \"a\"\nend\nmodule B\n  def self.included(base) = base.include(A)\nend\nclass Q\n  include B\n  #{G}\nend\n", "Q.new.get"],
  ["extend hook class methods", "module A\n  def hash = \"a\"\nend\nmodule B\n  def self.included(base) = base.extend(A)\nend\nclass Q\n  include B\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["superclass call", "def pick = Class.new { def hash = \"a\" }\nclass Q < pick\n  #{G}\nend\n", "Q.new.get"],
  ["superclass const", "class Z\n  def hash = \"a\"\nend\nRow = Z\nclass Q < Row\n  #{G}\nend\n", "Q.new.get"],
  ["Class.new block with def", "Row = Class.new { def hash = \"a\" }\nclass Q < Row\n  #{G}\nend\n", "Q.new.get"],
  ["Class.new self reopened", "Q = Class.new { def hash = \"a\" }\nclass Q\n  #{G}\nend\n", "Q.new.get"],
  ["Struct reopened", "FIELDS = \"id hash\".split.map(&:to_sym)\nQ = Struct.new(*FIELDS)\nclass Q\n  #{G}\nend\n", "Q.new(1, \"a\").get"],
  ["def in class_eval", "class Q\n  class_eval { def hash = \"a\" }\n  #{G}\nend\n", "Q.new.get"],
  ["def in own macro", "class Row\n  def self.make = class_eval { def hash = \"a\" }\n  make\nend\nclass Q < Row\n  #{G}\nend\n", "Q.new.get"],
  ["def in def", "class Q\n  def set\n    def hash = \"a\"\n  end\n  #{G}\nend\n", "Q.new.tap(&:set).get"],
  ["def in Q.instance_eval", "class Q\n  def self.get = hash\nend\nQ.instance_eval { def hash = \"a\" }\n", "Q.get", "Q.get"],
  ["undef then missing", "class Q\n  undef_method :hash\n  def method_missing(*) = \"a\"\n  def respond_to_missing?(*) = true\n  #{G}\nend\n", "Q.new.get"],
  ["BasicObject", "class Q < BasicObject\n  def method_missing(*) = \"a\"\n  #{G}\nend\n", "Q.new.get"],
  ["other object", "class Row\n  attr_reader(*\"id hash\".split)\n  def initialize = @hash = \"a\"\nend\nclass Q\n  def get = Row.new.hash\nend\n", "Q.new.get"],
  ["refine", "class Q\n  #{G}\nend\nmodule R\n  refine(Q) { def hash = \"a\" }\nend\n", "Q.new.get"],
]
