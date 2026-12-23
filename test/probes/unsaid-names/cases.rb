# frozen_string_literal: true
# An attribute macro whose name the text does not say may define any name,
# as define_method does: a superclass whose `attr_reader(*FIELDS)` makes
# `hash` answers ahead of Object. Each row was `::Integer` for "a" where
# only define_method and its like counted.
LIST = "FIELDS = \"id hash\".split.freeze\n"
SET = "def initialize = @hash = \"a\""
WORD = "\"hashes\"[0, 4]"
MACROS = {
  "attr_reader of a list" => "attr_reader(*FIELDS)",
  "attr of a list" => "attr(*FIELDS)",
  "attr_accessor of a list" => "attr_accessor(*FIELDS)",
  "attr_reader of a name and a list" => "attr_reader :size, *FIELDS",
  "attr_reader of a word" => "attr_reader #{WORD}",
  "attr_reader of a value" => "attr_reader(ENV.fetch(\"NO_SUCH_NAME\", \"hash\"))",
  "attr_reader of a joined word" => "attr_reader \"ha\#{\"sh\"}\"",
  "each attr_reader" => "FIELDS.each { |name| attr_reader name }",
  "each attr_reader by a method object" => "FIELDS.each(&method(:attr_reader))",
  "a sent attr_reader" => "send(:attr_reader, *FIELDS)",
  "a sent attr_reader with the list" => "public_send(*[:attr_reader, *FIELDS])",
  "a sent attr_reader of a name" => "send(:attr_reader, :hash)",
  "class_eval" => "class_eval { attr_reader(*FIELDS) }",
  "class_eval of a name" => "class_eval { attr_reader :hash }",
  "an alias of attr_reader" => "class << self\n  alias field attr_reader\nend\nfield(*FIELDS)",
  "an alias of attr_reader, a name" => "class << self\n  alias field attr_reader\nend\nfield :hash",
  "attr_reader written out" => "attr_reader :hash",
  "attr_reader on self" => "self.attr_reader :hash",
  "each of a list written out" => "%i[id hash].each { |name| attr_reader name }"
}.freeze
CASES = MACROS.map { |name, text|
  [name, "#{LIST}class Row\n#{"#{text}\n#{SET}".gsub(/^/, "  ")}\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"]
} + [
  ["on the class from outside", "#{LIST}class Row\n  #{SET}\nend\nRow.attr_reader(*FIELDS)\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["on the class from outside, a name", "class Row\n  #{SET}\nend\nRow.attr_reader :hash\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["a module's list", "#{LIST}module Fields\n  attr_reader(*FIELDS)\nend\nclass Q\n  include Fields\n  #{SET}\n  def get = hash\nend\n", "Q.new.get"],
  ["a macro of the app's own", "#{LIST}module Fields\n  def fields(*names) = names.each { attr_reader _1 }\nend\nclass Row\n  extend Fields\n  fields(*FIELDS)\n  #{SET}\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["Class.new", "#{LIST}Row = Class.new do\n  attr_reader(*FIELDS)\n  #{SET}\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"],
  ["on the class's own side", "#{LIST}class Q\n  class << self\n    attr_reader(*FIELDS)\n  end\n  @hash = \"a\"\n  def self.get = hash\nend\n", "Q.get", "Q.get"],
  ["attr_writer of a list", "WRITERS = \"id name\".split.freeze\nclass Q\n  attr_writer(*WRITERS)\n  def initialize = @name = 1\n  attr_reader :name\n  def get\n    self.name = \"a\"\n    name\n  end\nend\n", "Q.new.get"],
  ["a list of another class", "#{LIST}class Other\n  attr_reader(*FIELDS)\nend\nclass Q\n  def get = hash\nend\n", "Q.new.get"],
  ["only names written out", "class Q\n  attr_reader :id, \"size\"\n  def initialize = @id = 1\n  def get = hash\nend\n", "Q.new.get"]
]
