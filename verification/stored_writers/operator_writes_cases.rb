# frozen_string_literal: true

# A writer called by an operator: `r.x &&= 1`, `r.x ||= 1`, `r.x += 1`,
# alone and beside other writes on the same line. Each form has a record
# class and an attribute of its own, and `kept` gives it a String. In the
# form of bin/probe, all in one booted shop.
tap = ->(body) { ->(x) { "  def self.odd(text) = kept.tap { |r| #{body.gsub("X", x)} }\n" } }
lines = ->(body) { ->(x) { "  def self.odd(text)\n    r = kept\n#{body.gsub("X", x).gsub(/^/, "    ")}\n    r\n  end\n" } }
FORMS = {
  "right, nothing beside" => [->(_) { "" }, "\"a\""],
  "right, a String" => [tap.("r.X = \"b\""), "\"b\""],
  "right, &&= a String" => [tap.("r.X &&= \"b\""), "\"b\""],
  "right, two Strings" => [tap.("r.X = \"\"; r.X += \"b\""), "\"b\""],
  "a number, plain" => [tap.("r.X = 1"), "1"],
  "&&=" => [tap.("r.X &&= 1"), "1"],
  "&&=, on a line" => [lines.("r.X &&= 1"), "1"],
  "&&= by a safe call" => [tap.("r&.X &&= 1"), "1"],
  "= and &&=" => [tap.("r.X = \"\"; r.X &&= 1"), "1"],
  "= and &&=, over lines" => [lines.("r.X = \"\"\nr.X &&= 1"), "1"],
  "+= and &&=" => [tap.("r.X += \"b\"; r.X &&= 1"), "1"],
  "+= and &&=, over lines" => [lines.("r.X += \"b\"\nr.X &&= 1"), "1"],
  "&&= and +=" => [tap.("r.X &&= 1; r.X += 1"), "2"],
  "&&= twice" => [tap.("r.X &&= \"b\"; r.X &&= 1"), "1"],
  "= twice, a line" => [tap.("r.X = \"b\"; r.X = 1"), "1"],
  "||= after nil" => [tap.("r.X = nil; r.X ||= 1"), "1"],
  "||= after nil, over lines" => [lines.("r.X = nil\nr.X ||= 1"), "1"],
  "||= of a new one" => [->(x) { "  def self.odd(text) = new.tap { |r| r.#{x} ||= 1 }\n" }, "1"],
  "&&= of a value" => [tap.("r.X &&= text.to_s.size"), "1"],
  "= and &&= of a value" => [tap.("r.X = \"\"; r.X &&= text.to_s.size"), "1"],
  "&&= in a condition" => [tap.("1 if (r.X &&= 1)"), "1"],
  "&&= as an argument" => [tap.("[r.X &&= 1]"), "1"],
  "&&= before a String" => [tap.("text ? (r.X &&= 1) : (r.X &&= \"b\")"), "1"],
  "&&= on it" => [->(x) { "  def self.odd(text) = kept.tap { it.#{x} &&= 1 }\n" }, "1"],
  "&&= on _1" => [->(x) { "  def self.odd(text) = kept.tap { _1.#{x} &&= 1 }\n" }, "1"],
  "&&= on self" => [->(x) { "  def odd(text) = self.#{x} &&= 1\n" }, "1"],
  "= and &&= on self" => [->(x) { "  def odd(text)\n    self.#{x} = \"\"; self.#{x} &&= 1\n  end\n" }, "1"],
  "&&= in instance_eval" => [->(x) { "  def self.odd(text) = kept.tap { |r| r.instance_eval { self.#{x} &&= 1 } }\n" }, "1"],
  "+= a number" => [->(x) { "  def self.odd(text) = new.tap { |r| r.#{x} = 1; r.#{x} += 1.5 }\n" }, "2.5"],
  "+= gives another class" => [->(x) { "  def self.odd(text) = new.tap { |r| r.#{x} = Date.current; r.#{x} -= Date.current }\n" }, "0r"],
  "<<= on a list" => [->(x) { "  def self.odd(text) = new.tap { |r| r.#{x} = [1]; r.#{x} |= [\"b\"] }\n" }, "[1, \"b\"]"],
  "several targets, a line" => [tap.("r.X = \"\"; r.X, _ = 1, 2"), "1"],
  "a write in the value of a write" => [tap.("r.X = (r.X = 1).to_s; r.X = 1 if text"), "1"]
}.freeze
WORD = ->(at) { "zop#{("aa".."zz").to_a[at]}" }
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => FORMS.each_value.with_index.to_h do |(more, _), at|
    word = WORD.(at)
    ["app/models/#{word}.rb", "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more.(word)}end\n"]
  end
}.freeze
CASES = FORMS.map.with_index { |(name, (_, value)), at| [name, nil, value, "#{WORD.(at).capitalize}##{WORD.(at)}"] }.freeze
