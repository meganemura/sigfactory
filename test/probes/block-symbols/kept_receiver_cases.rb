# frozen_string_literal: true

# A method passed to `tap` or `each` may be another body than the one the
# checker reads. The call gives its receiver back all the same, but the other
# body may put a value of another type into a list that it runs on.
# [name, source, expression, value, target]
ODD = "class Odd\n  def to_s = nil\nend\nclass List < Array\n  def rotate! = push(\"odd\")\nend\nmodule Loud\n  def rotate! = push(\"odd\")\nend\n"
CASES = [
  ["each gives the list back (right)", "#{ODD}class Box\n  def go = [Odd.new].each(&:to_s).size\nend\n", "Box.new.go", "Box#go"],
  ["tap gives the object back (right)", "#{ODD}class Box\n  def go = Odd.new.tap(&:to_s)\nend\n", "Box.new.go", "Box#go"],
  ["a list in a list", "#{ODD}class Box\n  def go\n    lists = [List.new([1])]\n    lists.each(&:rotate!)\n    lists.first&.last\n  end\nend\n", "Box.new.go", "Box#go"],
  ["a list", "#{ODD}class Box\n  def go\n    list = [1]\n    list.extend(Loud)\n    list.tap(&:rotate!)\n    list.last\n  end\nend\n", "Box.new.go", "Box#go"],
  ["a list in a list with a module", "#{ODD}class Box\n  def go\n    lists = [[1].extend(Loud)]\n    lists.each(&:rotate!)\n    lists.first&.last\n  end\nend\n", "Box.new.go", "Box#go"],
  ["an each of a list of its own", "class Own < Array\n  def each = yield(self.class.new)\nend\nclass Odd\n  def to_s = nil\nend\nclass Box\n  def go = Own.new([Odd.new]).each(&:to_s)\nend\n", "Box.new.go", "Box#go"]
].freeze
