# frozen_string_literal: true

# A write of an instance variable in a `case` with `in`, or in another place
# where a pattern stands. The checkers say nothing of the lines there.
# bin/probe-mutate found the write in the matched value. A method reads the
# variable, since a signature leaves an untyped one out.
write = ->(line) { "class Q\n  def initialize\n    #{line}\n  end\n  def w = @x = \"s\"\n  def got = @x\nend\n" }

CASES = [
  ["control: no pattern", write.("@x = 1")],
  ["control: a branch of when", write.("case [1]\n    when Array then @x = 1\n    end")],
  ["control: the value that when asks", write.("case (@x = 1)\n    when Integer then 2\n    end")],
  ["a branch of in", write.("case [1]\n    in [Integer]\n      @x = 1\n    end")],
  ["the value that in matches", write.("case { v: (@x = 1) }\n    in { v: }\n      v\n    end")],
  ["the guard of in", write.("case 1\n    in Integer if (@x = 1)\n      2\n    end")],
  ["the value of a rightward pattern", write.("{ v: (@x = 1) } => { v: }")],
  ["the value of a pattern that asks", write.("(@x = [1].first) in Integer")]
].map { |name, source| [name, source, "Q.new.got", "Q#got"] }.push(
  ["a return in a branch of in", "class Q\n  def get\n    case 1\n    in Integer then return 1\n    end\n    \"s\"\n  end\nend\n", "Q.new.get"],
  ["control: a return in a branch of when", "class Q\n  def get\n    case 1\n    when Integer then return 1\n    end\n    \"s\"\n  end\nend\n", "Q.new.get"]
).freeze
