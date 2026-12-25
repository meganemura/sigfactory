# frozen_string_literal: true

# What a target takes from a call's value, and whether it is another name of a
# list that a variable holds. A part of an untyped value or of a list of texts
# holds back nothing else in the def.
q = ->(body, rest = "") { "class Q\n  def initialize\n    @v = [1]\n    @n = 0\n  end\n#{body.lines.map { "  #{_1.chomp}\n" }.join}  def got = @v\n  def count = @n\nend\n#{rest}" }
got = "q = Q.new; q.go; q.got"

CASES = [
  ["PT1 control: parts of a text", q.("def go\n  @n = 1\n  a, b = \"x/y\".split(\"/\")\n  show(a, b)\nend\ndef show(a, b) = a"), "q = Q.new; q.go; q.count", "Q#count"],
  ["PT2 control: parts of an untyped value", q.("def go(o = nil)\n  @n = 1\n  a, b = o.to_s.dup.public_send(:split, \"/\")\n  show(a, b)\nend\ndef show(a, b) = a"), "q = Q.new; q.go; q.count", "Q#count"],
  ["PT3 a method that gives the list back", q.("def pair(x) = [x, 1]\ndef go\n  a, = pair(@v)\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT4 the same with two targets", q.("def pair(x) = [x, 1]\ndef go\n  a, b = pair(@v)\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT5 a list of the reader's own", q.("def both = [@v, @n]\ndef go\n  a, b = both\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT6 an untyped call", q.("def go\n  a, b = Hash.new { |_, k| k }[[@v, 1]]\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT7 a call by a name", q.("def both = [@v, @n]\ndef go\n  a, b = public_send(\"bo\" + \"th\")\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT8 a block's value", q.("def go\n  a, b = [@v].map { [_1, 2] }.first\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT9 a part handed on", q.("def both = [@v, @n]\ndef go\n  a, b = public_send(\"bo\" + \"th\")\n  fill(a)\nend\ndef fill(x) = x << \"s\""), got, "Q#got"],
  ["PT10 a part kept, then changed", q.("def go\n  a, b = [[1], 2].then { _1 }\n  @v = a\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT11 a part of an untyped value kept, then changed", q.("def go(o = [[1], 2])\n  a, b = o\n  @v = a\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT12 a tap", q.("def go\n  a, b = [@v, 1].tap { _1 }\n  a.push(\"s\")\nend"), got, "Q#got"],
  ["PT13 a lambda", q.("def go\n  f = -> { [@v, 1] }\n  a, b = f.call\n  a.push(\"s\")\nend"), got, "Q#got"],
  ["PT14 another object's list", q.("def go\n  a, b = Box.new(@v).pair\n  a << \"s\"\nend", "class Box\n  def initialize(v) = @w = v\n  def pair = [@w, 1]\nend\n"), got, "Q#got"],
  ["PT15 a nested target", q.("def both = [[@v, 1], 2]\ndef go\n  (a, b), c = both\n  a << \"s\"\nend"), got, "Q#got"],
  ["PT16 a rest", q.("def both = [@v, 1]\ndef go\n  *a, b = both\n  a.first << \"s\"\nend"), got, "Q#got"],
  ["PT17 split of a class of the app", q.("def go\n  a, b = Cut.new(@v).split(\"/\")\n  a << \"s\"\nend", "class Cut\n  def initialize(v) = @w = v\n  def split(_) = [@w, 1]\nend\n"), got, "Q#got"],
  ["PT18 a hash's values", q.("def go\n  a, b = { x: @v, y: 1 }.values\n  a << \"s\"\nend"), got, "Q#got"]
].freeze
