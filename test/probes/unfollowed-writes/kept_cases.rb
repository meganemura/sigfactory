# frozen_string_literal: true

# After `a = x`, a checker reads `a ||= y` as `a = y`, so it leaves out what x
# gave where that is true, and `a &&= y` leaves out nil and false.
# A name that starts with "right" is a control whose value fits its type.
kept = ->(from, write, use, more = "") { ["class Desk\n  attr_reader :kept\n  def initialize(on) = @on = on\n  def pick\n    a = #{from}\n    #{write}\n    #{use}\n  end\n#{more}end\n", "Desk.new(true).pick", "Desk#pick"] }
one = "@on ? 1 : nil"
CASES = [
  ["read by a call", *kept.(one, "a ||= \"s\"", "a.then { _1 }")],
  ["an element", *kept.(one, "a ||= \"s\"", "[a].first")],
  ["handed on", *kept.(one, "a ||= \"s\"", "held(a)", "  private def held(one) = one\n")],
  ["a variable", kept.(one, "a ||= \"s\"", "@kept = a\n    self").first, "Desk.new(true).pick.kept", "Desk#kept"],
  ["two in a row", *kept.(one, "a ||= \"s\"\n    a ||= :b", "[a].first")],
  ["in a branch before", "class Desk\n  def initialize(on) = @on = on\n  def pick\n    if @on\n      a = 1\n    end\n    a ||= \"s\"\n    [a].first\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"],
  ["in a block", *kept.(one, "[1].each { a ||= \"s\" }", "[a].first")],
  ["a nil that &&= keeps", kept.(one, "a &&= \"s\"", "[a].first").first, "Desk.new(false).pick", "Desk#pick"],
  ["a false that &&= keeps", kept.("@on", "a &&= \"s\"", "[a].first").first, "Desk.new(false).pick", "Desk#pick"],
  ["a parameter", "class Desk\n  def pick(a)\n    a ||= \"s\"\n    [a].first\n  end\nend\nDesk.new.pick(1)\n", "Desk.new.pick(1)", "Desk#pick"],
  ["a default", "class Desk\n  def pick(a = nil)\n    a ||= \"s\"\n    [a].first\n  end\nend\nDesk.new.pick(1)\n", "Desk.new.pick(1)", "Desk#pick"],
  ["a true that ||= keeps", *kept.("@on", "a ||= \"s\"", "[a].first")],
  ["a loop writes it later", "class Desk\n  def pick\n    a = nil\n    out = nil\n    2.times do\n      a ||= \"s\"\n      out = [a].first\n      a = 1\n    end\n    out\n  end\nend\n", "Desk.new.pick", "Desk#pick"],
  ["a while loop writes it later", "class Desk\n  def pick\n    a = nil\n    n = 0\n    while n < 2\n      a ||= \"s\"\n      out = [a].first\n      a = 1\n      n += 1\n    end\n    out\n  end\nend\n", "Desk.new.pick", "Desk#pick"],
  ["the end of a body", *kept.(one, "", "a ||= \"s\"")],
  ["the end of a branch", *kept.(one, "", "if @on\n      a ||= \"s\"\n    else\n      :no\n    end")],
  ["a value written on", *kept.(one, "b = (a ||= \"s\")", "[b].first")],
  ["an argument", *kept.(one, "", "[a ||= \"s\"].first")],
  ["a condition", *kept.(one, "", "if (a ||= \"s\")\n      [a].first\n    end")],
  ["a refused write before", *kept.("Integer(\"1\", 10, 3, 4) rescue 1", "a ||= \"s\"", "[a].first")],
  ["after a rescue", "class Desk\n  def pick\n    begin\n      a = 1\n      raise \"x\"\n    rescue\n      a ||= \"s\"\n    end\n    [a].first\n  end\nend\n", "Desk.new.pick", "Desk#pick"],
  ["a writer in a block", "class Desk\n  def pick\n    a = nil\n    set = -> { a = 1 }\n    set.call\n    a ||= \"s\"\n    [a].first\n  end\nend\n", "Desk.new.pick", "Desk#pick"],
  ["a method typed late", *kept.("found", "a ||= spare", "[a].first", "  private def found = held(1)\n  private def spare = held(\"s\")\n  private def held(one) = one\n")],
  ["a method typed late, on a condition", *kept.("found", "a ||= spare unless @on", "a", "  private def found = @on ? 1 : nil\n  private def spare = [\"s\"].first\n")],
  ["a method typed late, then replaced in a block", *kept.("found", "a ||= found\n    [1].each { a = spare }", "[a].first", "  private def found = @on ? 1 : nil\n  private def spare = \"s\"\n")],
  ["a method typed late, tested", *kept.("found", "a ||= spare if @on\n    a.to_s if a", "[a].first", "  private def found = @on ? 1 : nil\n  private def spare = \"s\"\n")],
  ["a method typed late, after a rescue", "class Desk\n  def pick\n    a = found\n    begin\n      a = spare\n      raise \"x\"\n    rescue\n      a &&= :b\n    end\n    [a].first\n  end\n  private def found = 1\n  private def spare = nil\nend\n", "Desk.new.pick", "Desk#pick"],
  ["right, no write before", "class Desk\n  def pick\n    a ||= \"s\"\n    [a].first\n  end\nend\n", "Desk.new.pick", "Desk#pick"]
].freeze
