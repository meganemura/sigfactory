# frozen_string_literal: true

# A method of Ruby's own that goes through another one, which the project
# defines on the class: `map` of a Set calls its `each`, `sum` calls `+`, and
# `flatten` calls `to_ary` of each element. The call names only the first.
SET = "require \"set\"\nclass Set\n  def each = yield(:s)\nend\n"
FORMS = ["Set[1].map { |v| v }", "Set[1].to_a", "Set[1].first", "Set[1].select { true }.to_a", "Set[1].min", "Set[1].sort", "Set[1].each_slice(1).to_a", "Set[1].inject { |a, b| b }", "Set[1].to_a.first", "Set[1].partition { true }", "Set[1].reduce(1) { |a, b| b }", "Set[1].find { true }"]

CASES = FORMS.map { |f| ["set: #{f}", SET + "class Q\n  def get = #{f}\nend\n", "Q.new.get", "Q#get"] } +
FORMS.map { |f| ["hash: #{f}", "class Hash\n  def each = yield(:s)\nend\nclass Q\n  def get = #{f.sub("Set[1]", "{ a: 1 }")}\nend\n", "Q.new.get", "Q#get"] } + [
  ["sum", "class Integer\n  def +(o) = :s\nend\nclass Q\n  def get = [1, 2].sum\nend\n", "Q.new.get", "Q#get"],
  ["Array()", "class String\n  def to_ary = [:s]\nend\nclass Q\n  def get = Array(\"a\")\nend\n", "Q.new.get", "Q#get"],
  ["flatten", "class String\n  def to_ary = [:s]\nend\nclass Q\n  def get = [\"a\"].flatten\nend\n", "Q.new.get", "Q#get"],
  ["own each control", "class Own\n  def each = yield(:s)\nend\nclass Q\n  def get = [1].each_slice(1).to_a\nend\n", "Q.new.get", "Q#get"],
  ["flat_map", "class String\n  def to_ary = [:s]\nend\nclass Q\n  def get = [1].flat_map { \"a\" }\nend\n", "Q.new.get", "Q#get"],
  ["zip", "class Range\n  def each = yield(:s)\nend\nclass Q\n  def get = [1].zip(1..2)\nend\n", "Q.new.get", "Q#get"],
  ["splat range", "class Range\n  def to_a = [:s]\nend\nclass Q\n  def get = [*(1..2)]\nend\n", "Q.new.get", "Q#get"],
  ["range map", "class Range\n  def each = yield(:s)\nend\nclass Q\n  def get = (1..2).map { _1 }\nend\n", "Q.new.get", "Q#get"]
]
