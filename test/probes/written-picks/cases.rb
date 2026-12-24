# frozen_string_literal: true

# A pick from a list written out is one of its elements, so it is nil only
# where an element is, or where other code answers the pick.
def held(name, body, rest: "", around: "", value: "Crate.new.pick") = [name, "#{around}class Crate\n  def pick = #{body}\n  def count = 3\n#{rest}end\n", value, "Crate#pick"]
CASES = [
  held("the larger of two", "[count, 0].max"),
  held("behind a list with a first one", "[1, *[]].last"),
  held("a string of a word list", "%w[red blue].sample"),
  held("an element that is nil", "[ENV[\"NO_SUCH_KEY\"], \"a\"].first"),
  held("only nils", "[ENV[\"NO_SUCH_KEY\"], ENV[\"NO_SUCH_KEY\"]].max"),
  held("a list that a splat leaves empty", "[*rest].first", rest: "  def rest = [].map { 1 }\n"),
  held("no element asked for", "[count, 0].first(0)"),
  held("a block that picks", "[count, 0].min { |a, b| b <=> a }"),
  held("Array reopened", "[count, 0].max", around: "class Array\n  def max = nil\nend\n"),
  held("a module in front of Array", "[count, 0].max", around: "module Least\n  def max = nil\nend\nArray.prepend(Least)\n"),
  held("a refinement", "[count, 0].max", around: "module Least\n  refine(Array) { def max = nil }\nend\nusing Least\n"),
  held("a method made by name", "[count, 0].max", around: "Array.define_method(:max) { nil }\n"),
  held("an alias", "[count, 0].max", around: "class Array\n  alias max any?\nend\n"),
  held("a local that holds one", "begin\n    n = 1\n    3.times { n = [n * 2, 5].min }\n    n\n  end")
].freeze
