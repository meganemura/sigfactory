# frozen_string_literal: true

# A block takes more than the call gives it, so a parameter has its default,
# and the checkers give it nil.
w = ->(body) { "class Q\n  def get\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["each second", w.("[1].each { |a, y = \"s\"| return y }\n2"), "Q.new.get"],
  ["map second", w.("[1].map { |a, y = \"s\"| y }"), "Q.new.get"],
  ["each first", w.("[1].each { |a = \"s\"| return a }\n2"), "Q.new.get"],
  ["tap second", w.("1.tap { |a, y = \"s\"| return y }\n2"), "Q.new.get"],
  ["times second", w.("1.times { |a, y = \"s\"| return y }\n2"), "Q.new.get"],
  ["pair", w.("[[1]].each { |a, y = \"s\"| return y }\n2"), "Q.new.get"],
  ["hash", w.("{ a: 1 }.each { |a, y, z = \"s\"| return z }\n2"), "Q.new.get"],
  ["keyword", w.("[1].each { |a, y: \"s\"| return y }\n2"), "Q.new.get"],
  ["destructured", w.("[[1]].each { |(a, y)| return y }\n2"), "Q.new.get"],
  ["lambda", w.("f = ->(a, y = \"s\") { y }\nf.call(1)"), "Q.new.get"],
  ["proc", w.("f = proc { |a, y = \"s\"| y }\nf.call(1)"), "Q.new.get"],
  ["yield", "class Q\n  def two = yield(1)\n  def get\n    two { |a, y = \"s\"| return y }\n    2\n  end\nend\n", "Q.new.get"],
  ["then", w.("1.then { |a, y = \"s\"| y }"), "Q.new.get"],
  ["none", w.("[].each { |a, y = \"s\"| return y }\nloop { |b = \"s\"| return b }\n2"), "Q.new.get"]
].freeze
