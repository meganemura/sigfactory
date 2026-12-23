# frozen_string_literal: true

# A method behind `tap(&:x)` or `each(&:x)` gives its value to nobody, but its
# body runs. Each form has a body that the checker does not name change what
# the receiver leads to. Beside it, where the name says "called", stands the
# same body behind a plain call.

BOX = "class Box\n  attr_reader :list, :note\n  def initialize\n    @list = [1]\n    @note = \"a\"\n  end\nend\n"
FILL = "list << \"x\""
SET = "@note = 5"
BELOW = ->(body, name = "to_s") { "#{BOX}class Low < Box\n  def #{name}\n    #{body}\n    \"\"\n  end\nend\n" }
MIXED = ->(body, name = "to_s") { "#{BOX}module Late\n  def #{name}\n    #{body}\n    \"\"\n  end\nend\n" }
RUN = "Desk.new.go"
desk = ->(line, more = "") { "class Desk\n  def box = [Low.new, Box.new].first\n  def go\n    #{line}\n  end\n#{more}end\n" }
one = ->(line) { "class Desk\n  def go\n    box = Box.new\n    box.extend(Late)\n    #{line}\n  end\nend\n" }
CASES = [
  ["control", BOX + "class Desk\n  def go = Box.new.tap(&:to_s).list.last\nend\n", RUN, "Desk#go"],
  ["below, list, tap", BELOW.(FILL) + desk.("box.tap(&:to_s).list.last"), RUN, "Desk#go"],
  ["below, list, called", BELOW.(FILL) + desk.("one = box\n    one.to_s\n    one.list.last"), RUN, "Desk#go"],
  ["below, variable, tap", BELOW.(SET) + desk.("box.tap(&:to_s).note"), RUN, "Desk#go"],
  ["below, variable, each", BELOW.(SET) + desk.("[box].each(&:to_s).first.note"), RUN, "Desk#go"],
  ["below, freeze", BELOW.(SET, "freeze") + desk.("box.tap(&:freeze).note"), RUN, "Desk#go"],
  ["extended, list, tap", MIXED.(FILL) + one.("box.tap(&:to_s).list.last"), RUN, "Desk#go"],
  ["extended, list, called", MIXED.(FILL) + one.("box.to_s\n    box.list.last"), RUN, "Desk#go"],
  ["extended, variable, tap", MIXED.(SET) + one.("box.tap(&:to_s).note"), RUN, "Desk#go"],
  ["a singleton def", BOX + "class Desk\n  def go\n    box = Box.new\n    def box.to_s = list << \"x\"\n    box.tap(&:to_s).list.last\n  end\nend\n", RUN, "Desk#go"],
  ["the variable narrowed before", BELOW.("@note = nil") + desk.("one = box\n    return \"b\" unless one.note\n    one.tap(&:to_s)\n    one.note"), RUN, "Desk#go"],
  ["the variable narrowed before, called", BELOW.("@note = nil") + desk.("one = box\n    return \"b\" unless one.note\n    one.to_s\n    one.note"), RUN, "Desk#go"],
  ["the desk's own, by each", BELOW.("DESK.first.kept << \"x\"") + "DESK = []\n" + desk.("DESK << self\n    [box].each(&:to_s)\n    kept.last", "  def kept = @kept ||= [1]\n"), RUN, "Desk#go"],
  ["a global list, by each", BELOW.("SEEN << \"x\"") + "SEEN = [1]\n" + desk.("[box].each(&:to_s)\n    SEEN.last"), RUN, "Desk#go"],
  ["throw", BELOW.("throw :done, 5") + desk.("catch(:done) { box.tap(&:to_s); \"a\" }"), RUN, "Desk#go"],
  ["StopIteration", BELOW.("raise StopIteration") + desk.("loop { return [box].each(&:to_s) }"), RUN, "Desk#go"],
  ["two on a line", BELOW.("", "to_s").sub("\"\"\n  end\nend", "5\n  end\nend") + desk.("[box.tap(&:to_s), box].map(&:to_s).first"), RUN, "Desk#go"],
  ["two on lines, one word each", BELOW.("", "to_s").sub("\"\"\n  end\nend", "5\n  end\nend") + desk.("[box.tap(&:to_s)]\n      .map(&:to_s).first"), RUN, "Desk#go"],
  ["a chain broken in lines", BELOW.("", "inspect").sub("\"\"\n  end\nend", "5\n  end\nend") + desk.("[box]\n      .each(&:inspect).map(\n        &:inspect\n      ).first"), RUN, "Desk#go"],
  ["own tap", BELOW.("", "to_s").sub("\"\"\n  end\nend", "5\n  end\n  def tap = yield(self)\nend") + desk.("box.tap(&:to_s)"), RUN, "Desk#go"],
  ["own tap by an attribute", "#{BOX}class Low < Box\n  FIELDS = %i[tap].freeze\n  attr_reader(*FIELDS)\nend\n" + desk.("box.tap(&:to_s)"), RUN, "Desk#go"],
  ["own each below Array", "#{BOX}class Row < Array\n  def each(&) = 5\nend\nclass Desk\n  def rows = [Row.new([Box.new]), [Box.new]].first\n  def go = rows.each(&:to_s)\nend\n", RUN, "Desk#go"],
  ["fields of a list, read", "class Box\n  FIELDS = %i[to_s].freeze\n  attr_reader(*FIELDS)\n  def initialize = @to_s = 5\nend\nclass Desk\n  def go = Box.new.to_s\nend\n", RUN, "Desk#go"],
  ["fields of a list, inspect in a class below", "class Box\nend\nclass Low < Box\n  FIELDS = [\"inspect\", :hash]\n  attr_reader *FIELDS\nend\nclass Desk\n  def box = [Low.new, Box.new].first\n  def go = box.inspect\nend\n", RUN, "Desk#go"],
  ["fields of a list written twice", "class Box\n  FIELDS = %i[size]\n  FIELDS = %i[to_s]\n  attr_reader(*FIELDS)\nend\nclass Desk\n  def go = Box.new.to_s\nend\n", RUN, "Desk#go"],
  ["fields of a list, an outer one", "FIELDS = %i[to_s]\nclass Box\n  attr_reader(*FIELDS)\nend\nclass Desk\n  def go = Box.new.to_s\nend\n", RUN, "Desk#go"]
].freeze
