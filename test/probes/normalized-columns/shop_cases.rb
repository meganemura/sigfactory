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
  "a chain of text (right)" => ["->(one) { one.strip.downcase.gsub(/ /, \"\") }", "\"a\""]
}.freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => FORMS.values.each_with_index.to_h do |(with, _, column), at|
    ["app/models/norm#{at}.rb", "class Norm#{at} < ApplicationRecord\n  self.table_name = \"customers\"\n  normalizes :#{column || "email"}, with: #{with}\n  def kept = #{column || "email"}\nend\n"]
  end.merge("config/initializers/chop.rb" => "class String\n  def chop = 1\nend\n")
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Norm#{at}#kept"] }.freeze
