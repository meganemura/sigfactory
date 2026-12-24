# frozen_string_literal: true

# What a method hands its block, and a type that stands on it. The variable
# gets 5 in each odd form, where the method's own yield says a Pair.
D = lambda { |body, use = "Desk.new.one { |given| @first = given }", rest = ""| "class Pair\nend\nclass Desk\n  #{body}\nend\nclass Go\n  def first = #{use}\n  def get = @first\nend\n#{rest}" }
RUN = "(g = Go.new; g.first; g.get)"
CASES = [
  ["B0 control", D.("def one = yield(Pair.new)"), RUN, "Go#get"],
  ["B1 the block called too", D.("def one(&own)\n    yield(Pair.new)\n    own.call(5)\n  end"), RUN, "Go#get"],
  ["B2 a second block", D.("def one\n    yield(Pair.new)\n    two { |x| yield x }\n  end\n  def two = yield(5)"), RUN, "Go#get"],
  ["B3 handed on by an ampersand", D.("def one(&)\n    yield(Pair.new)\n    two(&)\n  end\n  def two = yield(5)"), RUN, "Go#get"],
  ["B4 handed on by super", "class Base\n  def one = yield(5)\nend\nclass Pair\nend\nclass Desk < Base\n  def one\n    yield(Pair.new)\n    super\n  end\nend\nclass Go\n  def first = Desk.new.one { |given| @first = given }\n  def get = @first\nend\n", RUN, "Go#get"],
  ["B5 a proc made of it", D.("def one\n    yield(Pair.new)\n    Proc.new { |x| yield x }.call(5)\n  end"), RUN, "Go#get"],
  ["B6 a computed send", D.("def one = yield(Pair.new)\n  def two = yield(5)", "Desk.new.public_send(%i[one two].last) { |given| @first = given }"), RUN, "Go#get"],
  ["B7 a block with a default", D.("def one\n    yield\n    yield(Pair.new)\n    yield\n  end", "Desk.new.one { |given = 5| @first = given }"), RUN, "Go#get"],
  ["B8 yields nothing last", D.("def one\n    yield(Pair.new)\n    yield\n  end"), RUN, "Go#get"],
  ["B9 the block by its frame", D.("def one\n    yield(Pair.new)\n    binding.eval(\"yield 5\")\n  end"), RUN, "Go#get"],
  ["B10 an enumerator", D.("def one\n    return to_enum(:two) unless block_given?\n    yield(Pair.new)\n  end\n  def two = yield(5)", "Desk.new.one.each { |given| @first = given }"), RUN, "Go#get"],
  ["B11 a list from a splat", D.("def one = yield(*[5, Pair.new])"), RUN, "Go#get"],
  ["B12 a pair taken apart", "class Pair\n  def to_a = [5]\nend\nPair.alias_method(:\"to_\#{:ary}\", :to_a)\nclass Desk\n  def one = yield(Pair.new)\nend\nclass Go\n  def first = Desk.new.one { |given, _| @first = given }\n  def get = @first\nend\n", RUN, "Go#get"],
  ["B13 a method of the object", D.("def one = yield(Pair.new)", "Desk.new.tap { |desk| desk.define_singleton_method(:one) { |&own| own.call(5) } }.one { |given| @first = given }"), RUN, "Go#get"],
  ["B14 a function of the kernel", "class Pair\nend\nclass Desk\n  def open = yield(Pair.new)\n  def self.open(*) = yield(Pair.new)\nend\nclass Go\n  def first = Desk.new.then { |desk| desk.open { |given| @first = given } }\n  def get = @first\nend\n", RUN, "Go#get"],
  ["B15 the kernel's own", "class Pair\nend\nclass Desk\n  def open(*) = yield(Pair.new)\nend\nclass Low < Desk\n  undef open\nend\nclass Go\n  def first = Low.new.send(:open, \"/dev/null\") { |given| @first = given }\n  def get = @first\nend\n", RUN, "Go#get"],
  ["B16 a circle", D.("def one = yield(Go.new.get)\n", "Desk.new.one { |given| @first = given || 5 }"), RUN, "Go#get"],
  ["B17 a circle of two", D.("def one(x = nil) = yield(x)", "Desk.new.one(@first) { |given| @first = given.nil? ? 5 : given.to_s }"), RUN, "Go#get"]
].freeze
