# frozen_string_literal: true

# A def that changes a list gives what no element of the list decides
# (CalledEnds). The first cases should have a type; in the others an element
# of another class than the checker says decides the value.
# [name, source, expression, owner, method]
BOX = <<~RUBY
  class Box
    def initialize = @rows = [1]
    def rows = @rows
    def count = rows.size
    def label = "a"
    def me = self
RUBY
CASES = [
  ["CE right, a count", "#{BOX}  def go\n    rows << \"x\"\n    rows.each { |one| one.to_s }\n    rows.size\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE right, a method of its own", "#{BOX}  def go\n    list = rows\n    list << \"x\"\n    other = rows.first\n    puts(other.to_s)\n    me.label\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE right, two ways out", "#{BOX}  def go\n    rows << nil\n    return if rows.first.nil?\n    count\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE the list again", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an element read again", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows.last\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an element through a local", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    one = rows.last\n    one\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a call on an element", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows.last * 2\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an element as an argument", "#{BOX}  def go\n    list = [rows].first\n    list[0] = 1.5\n    1 + rows.last\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a sum", "#{BOX}  def go\n    list = [rows].first\n    list[0] = 1.5\n    rows.sum\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an arm the checker leaves out", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows.last.is_a?(String) ? \"a\" : 1\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an arm of a case", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    case rows.last\n    when String then label\n    else count\n    end\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE an element handed on", "#{BOX}  def same(one) = one\n  def go\n    list = [rows].first\n    list << \"x\"\n    same(rows.last)\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a method that a block gives", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows.each { |one| return one }\n    count\n  end\nend\n", "Box.new.tap { |box| box.rows.replace([\"y\"]) }.go", "::Box", "go"],
  ["CE a local a block writes", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    found = 1\n    rows.each { |one| found = one }\n    found\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a break with an element", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    rows.each { |one| break one if one.is_a?(String) }.size\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a parameter's own list", "#{BOX}  def self.go = new.send(:add, [1])\n\n  private\n\n  def add(list)\n    list << \"x\"\n    copy = list.itself\n    copy.last\n  end\nend\n", "Box.go", "::Box", "add"],
  ["CE right, a local written twice", "#{BOX}  def go\n    rows << \"x\"\n    one = rows.empty? ? 1 : nil\n    one ||= label if rows.first\n    one\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a local written twice, once with an element", "#{BOX}  def go\n    list = [rows].first\n    list[0] = 1.5\n    one = label\n    one = rows.last if rows.any?\n    one\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a local a rescue writes", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    one = 1\n    begin\n      raise rows.last\n    rescue => one\n    end\n    one\n  end\nend\n", "Box.new.go", "::Box", "go"],
  ["CE a local a pattern writes", "#{BOX}  def go\n    list = [rows].first\n    list << \"x\"\n    one = label\n    one = 2 if rows.empty?\n    rows => [*, one]\n    one\n  end\nend\n", "Box.new.tap { |box| box.rows.replace([:a]) }.go", "::Box", "go"],
  ["CE a local written from another", "#{BOX}  def go\n    list = [rows].first\n    list[0] = 1.5\n    two = rows.last\n    one = label\n    one = two if two\n    one\n  end\nend\n", "Box.new.go", "::Box", "go"]
].freeze
