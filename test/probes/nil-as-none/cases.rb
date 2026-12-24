# frozen_string_literal: true

# A nil that a method takes as no argument at all: `max(nil)` gives one
# element, though the overload that takes an argument gives a list. A value of
# no known type may be that nil, wherever it stands at the end of a call.
DATA = "require \"json\"\nclass Q\n  def none = JSON.parse(\"[null]\").first\n"
CASES = [
  ["NN right, a count in the text", "#{DATA}  def get = [3, 1].max(1)\nend\n", "Q.new.get"],
  ["NN right, one result either way", "#{DATA}  def get = \"a b\".split(none).size\nend\n", "Q.new.get"],
  ["NN right, a method that raises on a nil", "#{DATA}  def one = JSON.parse(\"[1]\").first\n  def get = [3, 1].first(one)\nend\n", "Q.new.get"],
  ["NN max", "#{DATA}  def get = [3, 1].max(none)\nend\n", "Q.new.get"],
  ["NN min through a local", "#{DATA}  def get\n    many = none\n    [3, 1].min(many)\n  end\nend\n", "Q.new.get"],
  ["NN max with a block", "#{DATA}  def get = [3, 1].max(none) { |one, other| one <=> other }\nend\n", "Q.new.get"],
  ["NN min_by", "#{DATA}  def get = [3, 1].min_by(none) { |one| -one }\nend\n", "Q.new.get"],
  ["NN a method of its own", "#{DATA}  def top(count = nil) = count ? [3, 1].first(count) : 3\n  def get = [1, 2].first(2).max(none)\nend\n", "Q.new.get"],
  ["NN after a list that changes", "#{DATA}  def rows = @rows ||= [1]\n  def get\n    list = [rows].first\n    list << nil\n    [3, 1].max(rows.last)\n  end\nend\n", "Q.new.get"]
].freeze
