# frozen_string_literal: true

# A column whose `normalizes` block gives another class than the column: the
# record keeps what the block gives until it is read again.
# [name, nil, run-time value, target]
FORMS = {
  "a symbol" => ["-> { it.to_sym }", ":a"],
  "a number" => ["->(one) { one.length }", "1"],
  "one of two" => ["->(one) { one.empty? ? 1 : one }", "1"],
  "an object that answers call" => ["Class.new { def call(one) = one.to_sym }.new", ":a"],
  "a method object" => [":to_sym.to_proc", ":a"],
  "a method of a String that the app writes" => ["-> { it.chop }", "1"],
  "two blocks, the last a symbol" => ["-> { it.strip }\n  normalizes :email, with: -> { it.to_sym }", ":a"],
  "nil for an empty one" => ["-> { it.presence }", "nil", "name"],
  "nil, and a text again (right)" => ["-> { it.presence.to_s }", "\"a\"", "name"],
  "a return in a block" => ["->(one) { one.gsub(/a/) { return 5 } }", "5"],
  "a break in a block" => ["->(one) { one.gsub(/a/) { break 5 } }", "5"],
  "a return in an argument" => ["->(one) { one.delete((return 5 if true)) }", "5"],
  "a next in an argument" => ["->(one) { one.tr(\"a\", (next 5 if true)) }", "5"],
  "a return in a block of a block" => ["->(one) { one.sub(/a/) { [1].each { return 5 }; \"\" } }", "5"],
  "a return in an option" => ["->(one) { one.truncate(1, omission: (return 5 if true)) }", "5"],
  "a block that is nil" => ["->(one) { one.gsub(/a/, &nil) }", "\"a\".gsub(/a/)"],
  "a splat and no options" => ["->(one) { one.gsub(*[/a/], **{}) }", "\"a\".gsub(/a/)"],
  "the Proc of a method" => ["method(:counted).to_proc", "1"],
  "a Proc with a call of its own" => ["BLOCK.dup.tap { |run| run.define_singleton_method(:call) { |_| 5 } }", "5"],
  "a string that gives another line" => ["->(one) { one.strip }\n  class_eval(\"normalizes :email, with: ->(one) { one.size }\", __FILE__, __LINE__ - 1)", "1"],
  "a block for a pattern (right)" => ["->(one) { one.gsub(/b/) { \"c\" } }", "\"a\""],
  "a chain of text (right)" => ["->(one) { one.strip.downcase.gsub(/ /, \"\") }", "\"a\""]
}.freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => FORMS.values.each_with_index.to_h do |(with, _, column), at|
    ["app/models/norm#{at}.rb", "class Norm#{at} < ApplicationRecord\n  self.table_name = \"customers\"\n  BLOCK = ->(one) { one.strip }\n  def self.counted(one) = [one].each { |two| two.strip }.size\n  normalizes :#{column || "email"}, with: #{with}\n  def kept = #{column || "email"}\nend\n"]
  end.merge("config/initializers/chop.rb" => "class String\n  def chop = 1\nend\n")
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Norm#{at}#kept"] }.freeze
