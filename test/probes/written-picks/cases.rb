# frozen_string_literal: true

# A pick from a list written out is one of its elements, so it is nil only
# where an element is, or where other code answers the pick.
HELD = ->(name, body, rest: "", around: "") { [name, "#{around}class Crate\n  def pick = #{body}\n  def count = 3\n#{rest}end\n", "Crate.new.pick", "Crate#pick"] }
CASES = [
  HELD.("the larger of two", "[count, 0].max"),
  HELD.("behind a list with a first one", "[1, *[]].last"),
  HELD.("a string of a word list", "%w[red blue].sample"),
  HELD.("an element that is nil", "[ENV[\"NO_SUCH_KEY\"], \"a\"].first"),
  HELD.("only nils", "[ENV[\"NO_SUCH_KEY\"], ENV[\"NO_SUCH_KEY\"]].max"),
  HELD.("a list that a splat leaves empty", "[*rest].first", rest: "  def rest = [].map { 1 }\n"),
  HELD.("no element asked for", "[count, 0].first(0)"),
  HELD.("a block that picks", "[count, 0].min { |a, b| b <=> a }"),
  HELD.("Array reopened", "[count, 0].max", around: "class Array\n  def max = nil\nend\n"),
  HELD.("a module in front of Array", "[count, 0].max", around: "module Least\n  def max = nil\nend\nArray.prepend(Least)\n"),
  HELD.("a refinement", "[count, 0].max", around: "module Least\n  refine(Array) { def max = nil }\nend\nusing Least\n"),
  HELD.("a method made by name", "[count, 0].max", around: "Array.define_method(:max) { nil }\n"),
  HELD.("an alias", "[count, 0].max", around: "class Array\n  alias max any?\nend\n"),
  HELD.("a local that holds one", "begin\n    n = 1\n    3.times { n = [n * 2, 5].min }\n    n\n  end")
].freeze
