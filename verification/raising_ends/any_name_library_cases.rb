# frozen_string_literal: true
# The same question for any method of Ruby's that a def calls on self: a
# superclass whose attr_reader takes a name the text does not say answers
# `hash` ahead of Object.
#
#   bin/probe verification/raising_ends/any_name_library_cases.rb
#
# On main a624e2836 five are wrong on Steep and scarp, with inference on.
LIST = "FIELDS = \"id hash\".split.freeze\n"
SET = "def initialize = @hash = \"a\""
WORD = "\"hashes\"[0, 4]"
MAKERS = {
  "attr_reader of a list" => "attr_reader(*FIELDS)\n#{SET}", "attr_reader of a word" => "attr_reader #{WORD}\n#{SET}", "attr_accessor of a list" => "attr_accessor(*FIELDS)\n#{SET}", "each attr_reader" => "FIELDS.each { |name| attr_reader name }\n#{SET}",
  "attr_reader of a value" => "attr_reader(ENV.fetch(\"NAME\", \"hash\"))\n#{SET}", "define_method" => "define_method(#{WORD}) { \"a\" }", "attr_reader written out" => "attr_reader :hash\n#{SET}"
}.freeze
CASES = [["control", "class Q\n  def get = hash\nend\n", "Q.new.get"]] + MAKERS.map do |name, text|
  [name, "#{LIST}class Row\n#{text.gsub(/^/, "  ")}\nend\nclass Q < Row\n  def get = hash\nend\n", "Q.new.get"]
end
