# frozen_string_literal: true

# A text in backticks is a call of a method of that name, which Ruby lets a
# class or Kernel define again.
r = ->(b, d) { "class R\n  #{d}\n  def run\n    #{b}\n  end\nend\n" }
CASES = [
  ["CB1 control: a text the shell answers", r.("`echo a`", ""), "R.new.run", "R#run"],
  ["CB2 a method of the class", r.("`echo a`", "def `(text) = 1"), "R.new.run", "R#run"],
  ["CB3 a text of the form %x", r.("%x(echo a)", "def `(text) = 1"), "R.new.run", "R#run"],
  ["CB4 a method of Kernel", "module Kernel\n  def `(text) = 1\nend\n#{r.("`echo a`", "")}", "R.new.run", "R#run"],
  ["CB5 a text in a local", r.("made = `echo a`\n    made", "def `(text) = nil"), "R.new.run", "R#run"],
  ["CB6 one that define_method makes", r.("`echo a`", "define_method(:`) { |text| 1 }"), "R.new.run", "R#run"],
  ["CB7 a text with a value in it", r.("`echo \#{1}`", "def `(text) = 1"), "R.new.run", "R#run"],
  ["CB8 one of a class above", "class Above\n  def `(text) = 1\nend\n#{r.("`echo a`", "").sub("class R", "class R < Above")}", "R.new.run", "R#run"],
  ["CB9 one written with alias", r.("`echo a`", "def one(text) = 1\n  alias ` one"), "R.new.run", "R#run"],
].freeze
