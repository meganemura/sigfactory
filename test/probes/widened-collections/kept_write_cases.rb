# frozen_string_literal: true

# A local that `||=` or `&&=` writes may hold a list that the def changes, and
# the element read back may be of the class that the checker leaves out.
# A name that starts with "right" is a control whose value fits its type.
bag = ->(body, more = "") { ["class Bag\n  def initialize(on) = @on = on\n  def rows = @rows ||= [1]\n  def spare = [2]\n  def label = \"a\"\n#{more}  def pick\n#{body.gsub(/^/, "    ")}\n  end\nend\n", "Bag.new(true).pick", "Bag#pick"] }
CASES = [
  ["a list kept, then changed", *bag.("x = rows\nx ||= spare\nx << \"s\"\nx.last")],
  ["a list or the spare one", *bag.("x = @on ? nil : rows\nx ||= spare\nx << \"s\"\nx.last")],
  ["the kept list changed by its first name", *bag.("x = rows\ny = x\ny ||= spare\nx << \"s\"\ny.last")],
  ["the spare list changed by its own name", *bag.("two = spare\nx = nil\nx ||= two\ntwo << \"s\"\nx.last")],
  ["a list that &&= replaces", *bag.("two = spare\nx = rows\nx &&= two\ntwo << \"s\"\nx.last")],
  ["an element kept", *bag.("list = [rows].first\nlist[0] = 1.5\nx = rows.first\nx ||= label\nx")],
  ["an element as the spare", *bag.("list = [rows].first\nlist[0] = 1.5\nx = nil\nx ||= rows.first\nx")],
  ["a list written in a block", *bag.("x = nil\n[rows].each { |all| x ||= all }\nrows << \"s\"\nx.last")],
  ["a list kept on a condition", *bag.("x = spare\nx ||= rows if @on\nx << \"s\"\nx.last if x")],
  ["an instance variable's list", *bag.("rows\nx = @rows\nx ||= spare\nx << \"s\"\n@rows.last")],
  ["a list handed on", *bag.("x = rows\nx ||= spare\nadd(x)\nx.last", "  def add(list) = list << \"s\"\n")],
  ["a value typed late beside a list", *bag.("list = [rows].first\nlist[0] = 1.5\nx = found\nx ||= spare_found if @on\nx", "  def found = nil\n  def spare_found = rows.first\n")],
  ["right, a value beside a list", *bag.("rows << \"s\"\nx = @on ? nil : 1\nx ||= label\nx")],
  ["right, on a condition", *bag.("rows << \"s\"\nx = @on ? nil : 1\nx ||= label if rows.any?\nx")]
].freeze
