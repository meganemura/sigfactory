# frozen_string_literal: true

# A def that ends with a call with a block is read as `v=CALL;v`. The name
# has to be new to the def. These spell a `v` that the search for a word
# does not see: as a key with no value (`v:`), ahead of `::`, and right
# after a colon (`{a:v}`).
#
#   bin/probe --checker scarp verification/block_ends/names.rb
CASES = [
  ["a keyword, v:", "class Q\n  def get(v:)\n    { v: }.map { |_, _x| \"a\" }\n  end\n  def go = get(v: 1)\nend\n", "Q.new.get(v: 1)"],
  ["a keyword with a default, v:", "class Q\n  def get(v: 1)\n    { v: }.map { |_, _x| \"a\" }\n  end\n  def go = get(v: 1)\nend\n", "Q.new.get"],
  ["a method, v:", "class Q\n  def v = 1\n  def get\n    { v: }.map { |_, x| x }\n  end\nend\n", "Q.new.get"],
  ["a method, v::", "class Q\n  def v = [1]\n  def get\n    v::map { |x| x }\n  end\nend\n", "Q.new.get"],
  ["a method, {a:v}", "class Q\n  def v = 1\n  def get\n    {a:v}.map { |_, x| x }\n  end\nend\n", "Q.new.get"],
  ["a method, ?a:v", "class Q\n  def v = [1]\n  def get(one = false)\n    (one ?[\"a\"]:v).map { |x| x }\n  end\nend\n", "Q.new.get"],
  ["a method, in a block", "class Q\n  def v = 1\n  def get\n    [2].map { |x| { x:, v: } }.map { |one| one.fetch(:v) }\n  end\nend\n", "Q.new.get"],
  ["a control", "class Q\n  def one = 1\n  def get\n    { one: }.map { |_, x| x }\n  end\nend\n", "Q.new.get"]
].freeze
