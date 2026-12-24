# frozen_string_literal: true

# After `a = x`, a checker reads `a ||= y` as `a = y`, so it leaves out what x
# gave where that is true, and `a &&= y` leaves out nil and false.
# A name that starts with "right" is a control whose value fits its type.
kept = ->(from, write, use, more = "") { ["class Desk\n  attr_reader :kept\n  def initialize(on) = @on = on\n  def pick\n    a = #{from}\n    #{write}\n    #{use}\n  end\n#{more}end\n", "Desk.new(true).pick", "Desk#pick"] }
one = "@on ? 1 : nil"
CASES = {
  "read by a call" => kept.(one, "a ||= \"s\"", "a.then { _1 }"),
  "an element" => kept.(one, "a ||= \"s\"", "[a].first"),
  "handed on" => kept.(one, "a ||= \"s\"", "held(a)", "  private def held(one) = one\n"),
  "a variable" => [kept.(one, "a ||= \"s\"", "@kept = a\n    self").first, "Desk.new(true).pick.kept", "Desk#kept"],
  "two in a row" => kept.(one, "a ||= \"s\"\n    a ||= :b", "[a].first"),
  "in a branch before" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    if @on\n      a = 1\n    end\n    a ||= \"s\"\n    [a].first\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"],
  "in a block" => kept.(one, "[1].each { a ||= \"s\" }", "[a].first"),
  "a nil that &&= keeps" => [kept.(one, "a &&= \"s\"", "[a].first").first, "Desk.new(false).pick", "Desk#pick"],
  "a false that &&= keeps" => [kept.("@on", "a &&= \"s\"", "[a].first").first, "Desk.new(false).pick", "Desk#pick"],
  "a parameter" => ["class Desk\n  def pick(a)\n    a ||= \"s\"\n    [a].first\n  end\nend\nDesk.new.pick(1)\n", "Desk.new.pick(1)", "Desk#pick"],
  "a default" => ["class Desk\n  def pick(a = nil)\n    a ||= \"s\"\n    [a].first\n  end\nend\nDesk.new.pick(1)\n", "Desk.new.pick(1)", "Desk#pick"],
  "right, no write before" => ["class Desk\n  def pick\n    a ||= \"s\"\n    [a].first\n  end\nend\n", "Desk.new.pick", "Desk#pick"]
}.freeze
