# frozen_string_literal: true

# A column whose `normalizes` block calls a method of String that a text of the
# app gives another body, for one file or after the boot, when Reflect has
# already asked whose the method is.
# [name, nil, run-time value, target]
LATE = "class Late\n  def go = String.define_method(:swapcase) { |*| 5 }\n  def one(text) = text.define_singleton_method(:squish) { 5 }\nend\n"
FORMS = {
  "a method of String defined late" => ["", "->(one) { one.swapcase }", "5"],
  "a method that one text gets late" => ["", "->(one) { one.squish }", "5"],
  "a refinement of the file" => ["module Refined\n  refine(String) { def strip = 5 }\nend\nusing Refined\n\n", "->(one) { one.strip }", "5"],
  "a method that no text changes (right)" => ["", "->(one) { one.upcase }", "\"A\""]
}.freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => FORMS.values.each_with_index.to_h do |(before, with, _), at|
    ["app/models/late#{at}.rb", "#{before}class Late#{at} < ApplicationRecord\n  self.table_name = \"customers\"\n  normalizes :email, with: #{with}\n  def kept = email\nend\n"]
  end.merge("app/models/late.rb" => LATE)
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value, "Late#{at}#kept"] }.freeze
