# frozen_string_literal: true
# A definer that is given a name the text does not say stands where it cannot
# replace the def itself: ahead of it in the class, in a superclass, or in a
# module behind it. It gives the class a `raise` that returns.
#
#   bin/probe verification/raising_ends/any_name_cases.rb
#
# At e1d2b236f eleven are wrong on Steep and scarp, those of attr_reader and
# attr_accessor. PlainShadows, which holds the other definers, leaves these
# out, and Raises.free asks each definition whether it gives the name: one with
# no known name (names: nil) answers no.
OWN = "def get(flag = false) = flag ? \"a\" : raise"
LIST = "FIELDS = \"id raise\".split.freeze\n"
SET = "def initialize = @raise = 1"
WORD = "\"raised\"[0, 5]"
ahead = ->(text) { "#{LIST}class Q\n#{text.gsub(/^(?=.)/, "  ")}\n  #{OWN}\nend\n" }
behind = ->(text, head = "class Row") { "#{LIST}#{head}\n#{text.gsub(/^(?=.)/, "  ")}\nend\nclass Q#{" < Row" if head.start_with?("class")}\n#{"  include Row\n" if head.start_with?("module")}  #{OWN}\nend\n" }
MAKERS = {
  "attr_reader of a list" => "attr_reader(*FIELDS)\n#{SET}", "attr_reader of a word" => "attr_reader #{WORD}\n#{SET}", "attr_accessor of a list" => "attr_accessor(*FIELDS)\n#{SET}", "each attr_reader" => "FIELDS.each { |name| attr_reader name }\n#{SET}",
  "define_method" => "define_method(#{WORD}) { 1 }", "each define_method" => "FIELDS.each { |name| define_method(name) { 1 } }", "each class_eval" => "FIELDS.each { |name| class_eval \"def \#{name} = 1\" }",
  "alias_method" => "def one = 1\nalias_method #{WORD}, :one", "each alias_method" => "def one = 1\nFIELDS.each { |name| alias_method name, :one }", "undef_method" => "undef_method #{WORD}\ndef method_missing(*) = 1\ndef respond_to_missing?(*) = true",
  "def_delegators" => "extend Forwardable\ndef_delegators :row, *FIELDS\ndef row = Struct.new(:id, :raise).new(1, 1)"
}.freeze
CASES = [["control", ahead.("def low = 1"), "Q.new.get(true)"], ["control, a list with no raise", ahead.("attr_reader(*%w[id name])"), "Q.new.get(true)"]] + MAKERS.flat_map do |name, text|
  lib = name == "def_delegators" ? "require \"forwardable\"\n" : ""
  [["#{name}, ahead", lib + ahead.(text), "Q.new.get"], ["#{name}, in a parent", lib + behind.(text), "Q.new.get"], ["#{name}, in a module", lib + behind.(text, "module Row"), "Q.new.get"]]
end + [
  ["define_singleton_method, own", "class Q\n  define_singleton_method(#{WORD}) { 1 }\n  def self.get(flag = false) = flag ? \"a\" : raise\nend\n", "Q.get", "Q.get"],
  ["a parent's own", "class Row\n  define_singleton_method(#{WORD}) { 1 }\nend\nclass Q < Row\n  def self.get(flag = false) = flag ? \"a\" : raise\nend\n", "Q.get", "Q.get"],
  ["in class << self", "class Q\n  class << self\n    define_method(#{WORD}) { 1 }\n    def get(flag = false) = flag ? \"a\" : raise\n  end\nend\n", "Q.get", "Q.get"]
]
