# frozen_string_literal: true

# Bodies that no class statement shows the class to have: made by a macro of
# Forwardable or Delegate, by a Struct or a Data whose members the text does not
# name, or in a module or a superclass that is a value.
LIST = "FIELDS = \"id hash\".split.freeze\n"
SYMS = "FIELDS = \"id hash\".split.map(&:to_sym).freeze\n"
CASES = [
  ["def_delegators list", "require \"forwardable\"\n#{LIST}class Box\n  def hash = \"a\"\n  def id = 1\nend\nclass Row\n  extend Forwardable\n  def_delegators :@box, *FIELDS\n  def initialize = @box = Box.new\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["def_delegator name", "require \"forwardable\"\n#{LIST}class Row\n  extend Forwardable\n  def_delegator :@box, :to_s, FIELDS.last\n  def initialize = @box = 1\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["delegate name", "require \"forwardable\"\n#{LIST}class Box\n  def hash = \"a\"\n  def id = 1\nend\nclass Row\n  extend Forwardable\n  instance_delegate FIELDS => :@box\n  def initialize = @box = Box.new\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["def_delegators names", "require \"forwardable\"\nclass Box\n  def hash = \"a\"\n  def id = 1\nend\nclass Row\n  extend Forwardable\n  def_delegators :@box, :id, :hash\n  def initialize = @box = Box.new\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["struct of a list", "#{SYMS}class Q < Struct.new(*FIELDS)\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["struct const of a list", "#{SYMS}Row = Struct.new(*FIELDS)\nclass Q < Row\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["struct const of names", "Row = Struct.new(:id, :hash)\nclass Q < Row\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["data of a list", "#{SYMS}class Q < Data.define(*FIELDS)\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["data const of a list", "#{SYMS}Row = Data.define(*FIELDS)\nclass Q < Row\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["data const of names", "Row = Data.define(:id, :hash)\nclass Q < Row\n  def get = hash\nend\n", "Q.new(1, \"a\").get"],
  ["simpledelegator", "require \"delegate\"\nclass Box\n  def hash = \"a\"\nend\nclass Q < DelegateClass(Box)\n  def get = hash\nend\n", "Q.new(Box.new).get"],
  ["module_function", "module M\n  def hash = \"a\"\n  module_function(*instance_methods(false))\n  def self.get = hash\nend\n", "M.get", "M.get"],
  ["alias keyword", "class Row\n  def x = \"a\"\n  alias hash x\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
]
