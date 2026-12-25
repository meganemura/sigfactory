# frozen_string_literal: true

# A condition whose right side is a condition. Steep types the right side with
# what each outcome says of the locals, so what comes out of the parentheses
# must be read out of that before it is joined with the left side.
SOURCE = "class Src\n  def self.word(flag) = flag ? 'a' : nil\n  def self.yes?(list) = list.empty?\nend\n"
one = ->(body) { "#{SOURCE}class Q\n  def got(a, b = nil, c = nil) = #{body}\nend\nQ.new.got(nil)\n" }
CASES = [
  ["NC1 and, or", one.("[1].first && (Src.word(b) || :k)"), "Q.new.got(1)", "Q#got"],
  ["NC2 or, and", one.("Src.word(a) || (Src.word(b) && 1)"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC3 and, and", one.("Src.word(a) && (Src.word(b) && 1)"), "Q.new.got(1, 1)", "Q#got"],
  ["NC4 or, or", one.("Src.word(a) || (Src.word(b) || 1)"), "Q.new.got(nil)", "Q#got"],
  ["NC5 a predicate before", one.("Src.yes?([1]) || (Src.word(b) || 1)"), "Q.new.got(nil)", "Q#got"],
  ["NC6 the words", one.("(Src.word(a) and (Src.word(b) or 1))"), "Q.new.got(1)", "Q#got"],
  ["NC7 in a list", one.("[Src.word(a) || (Src.word(b) && 1)]"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC8 a local holds it", "#{SOURCE}class Q\n  def got(a, b = nil)\n    v = Src.word(a) || (Src.word(b) && 1)\n    v\n  end\nend\n", "Q.new.got(nil, 1)", "Q#got"],
  ["NC9 a variable holds it", "#{SOURCE}class Q\n  def set(a, b = nil)\n    @v = Src.word(a) || (Src.word(b) && 1)\n    nil\n  end\n  def got = @v\nend\n", "q = Q.new; q.set(nil, 1); q.got", "Q#got"],
  ["NC10 returned", "#{SOURCE}class Q\n  def got(a, b = nil)\n    return Src.word(a) || (Src.word(b) && 1) if [1].first\n    :k\n  end\nend\n", "Q.new.got(nil, 1)", "Q#got"],
  ["NC11 an arm of an if", one.("[1].first ? Src.word(a) || (Src.word(b) && 1) : :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC12 the only side that runs", one.("nil || (Src.word(b) || 1)"), "Q.new.got(nil)", "Q#got"],
  ["NC13 not of it", one.("Src.yes?([]) && !(Src.word(b) || 1)"), "Q.new.got(nil)", "Q#got"],
  ["NC14 a begin around it", one.("Src.word(a) || begin; Src.word(b) && 1; end"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC15 three deep", one.("(Src.word(1) && (Src.word(b) || 1)) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC16 three deep, no parentheses", one.("Src.word(1) && (Src.word(b) || 1) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC17 three deep on the right", one.("Src.word(a) || (Src.word(1) && (Src.word(b) || 1))"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC18 three deep with a local between", one.("(v = (Src.word(1) && (Src.word(b) || 1))) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC19 three deep with a write inside", one.("(Src.word(1) && (v = (Src.word(b) || 1))) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC20 three deep that only decides", one.("(Src.word(a) && (Src.word(b) || 1)) || nil ? 1 : :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC21 three deep, a begin", one.("(Src.word(1) && begin; Src.word(b) || 1; end) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC22 three deep, a not", one.("(Src.word(1) && !(Src.word(b) || 1)) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC23 three deep, a ternary", one.("(Src.word(1) && ([1].first ? Src.word(b) || 1 : 2)) || :k"), "Q.new.got(nil, 1)", "Q#got"],
  ["NC24 two of two", one.("(Src.word(1) && Src.word(b)) || (Src.word(b) && 1)"), "Q.new.got(nil, 1)", "Q#got"]
].freeze
