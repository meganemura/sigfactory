# frozen_string_literal: true

# What a guard keeps from a nil (`return 0 unless @top; @top`), where the way that empties the variable is not a call that the text shows
# between the two. `drop` is called on self alone, so no other object can reach it, unless a form says so. One class a case.
deck = lambda do |name, go, more = "", rest = ""|
  "class #{name}\n  def initialize(board = nil)\n    @board = board\n    @top = nil\n  end\n  def fill = @top = 1\n#{go.gsub(/^/, "  ")}\n#{more.gsub(/^(?=.)/, "  ")}\n  private def drop = @top = nil\nend\n#{rest}"
end
back = "def go\n  return 0 unless @top\n  %s\n  @top\nend"
rows = []
add = ->(id, title, go, run = "d = %s.new; d.fill; d.go", more: "", rest: "", target: "go") { name = "Deck#{id.capitalize}"; rows << ["#{id} #{title}", deck.(name, go, more, rest.gsub("DECK", name)), run.gsub("%s", name).gsub("BOARD", "Board#{id.capitalize}"), "#{name}##{target}"] }

add.("a1", "control: a guard", back % "1 + 1")
add.("a2", "control: drop is called on self", back % "drop")
# Blocks and methods that a variable or an odd call runs.
add.("b1", "a block kept in a variable", back % "@after.call", more: "def watch = @after = -> { drop }", rest: "").then { rows.last[2] = "d = DeckB1.new; d.watch; d.fill; d.go" }
add.("b2", "a block kept by initialize", back % "@board.call", "d = %s.made; d.fill; d.go", more: "def keep\n  @board = -> { drop }\n  self\nend\ndef self.made = new.keep")
add.("b3", "block.yield", "def go(&block)\n  return 0 unless @top\n  block.yield\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }")
add.("b4", "block[]", "def go(&block)\n  return 0 unless @top\n  block[]\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }")
add.("b5", "block.()", "def go(&block)\n  return 0 unless @top\n  block.()\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }")
add.("b6", "block.to_proc.call", "def go(&block)\n  return 0 unless @top\n  block.to_proc.call\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }")
add.("b7", "the block of an object", back % "@board.run", "d = %s.new(BOARD.new); d.watch; d.fill; d.go", more: "def watch = @board.on { drop }", rest: "class BoardB7\n  def on(&block) = @on = block\n  def run = @on.call\nend\n")
add.("b8", "a block kept in a list", back % "@hooks.each(&:call)", "d = %s.new; d.watch; d.fill; d.go", more: "def watch = @hooks = [-> { drop }]")
add.("b9", "a method made with a block", back % "tick", more: "define_method(:tick) { drop }")
add.("b10", "case of a lambda", "def go(&block)\n  return 0 unless @top\n  case 1\n  when block then 1\n  end\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }")
add.("b11", "a block handed on as an argument", "def go(&block)\n  return 0 unless @top\n  run(block)\n  @top\nend", "d = %s.new; d.fill; d.late", more: "def late = go { drop }\ndef run(one) = one.call")
add.("b12", "a block of a hash", back % "@hooks.fetch(:a).call", "d = %s.new; d.watch; d.fill; d.go", more: "def watch = @hooks = { a: -> { drop } }")
add.("b13", "a default of a hash", back % "@hooks[:a]", "d = %s.new; d.watch; d.fill; d.go", more: "def watch = @hooks = Hash.new { drop }")
add.("b14", "a lazy list", back % "@hooks.first", "d = %s.new; d.watch; d.fill; d.go", more: "def watch = @hooks = [1].lazy.map { drop }")
add.("b15", "a list read by next", back % "@hooks.next", "d = %s.new; d.watch; d.fill; d.go", more: "def watch = @hooks = Enumerator.new { |y| y << drop }")
add.("b16", "method_missing", back % "ping", more: "def method_missing(*) = @top = nil\ndef respond_to_missing?(*) = true")
add.("b17", "a method of one object", back % "@board.clear(1)", "d = %s.new; d.seen; d.fill; d.go", more: "def seen\n  one = self\n  @board = Object.new\n  @board.define_singleton_method(:clear) { |_| one.instance_eval { drop } }\nend")
# Turns: the read comes before the write, and comes again.
add.("c1", "a second turn of a block", "def go\n  return 0 unless @top\n  [1, 2].map do\n    it = show(@top)\n    drop\n    it\n  end.last\nend", more: "private def show(top) = [top].last", target: "show")
add.("c2", "a second turn of while", "def go\n  return 0 unless @top\n  n = 0\n  seen = 0\n  while (n += 1) < 3\n    seen = show(@top)\n    drop\n  end\n  seen\nend", more: "private def show(top) = [top].last", target: "show")
add.("c3", "loop", "def go\n  return 0 unless @top\n  n = 0\n  loop do\n    seen = show(@top)\n    drop\n    return seen if (n += 1) > 1\n  end\nend", more: "private def show(top) = [top].last", target: "show")
add.("c4", "the test of while", "def go\n  return 0 unless @top\n  drop while show(@top)\n  0\nend", more: "private def show(top) = [top].last", target: "show")
add.("c5", "retry", "def go\n  return 0 unless @top\n  n = 0\n  begin\n    n += 1\n    seen = show(@top)\n    drop\n    raise \"x\" if n < 2\n    seen\n  rescue StandardError\n    retry\n  end\nend", more: "private def show(top) = [top].last", target: "show")
add.("c6", "ensure", "def go\n  return 0 unless @top\n  begin\n    drop\n  ensure\n    @seen = show(@top)\n  end\n  @seen\nend", more: "private def show(top) = [top].last", target: "show")
add.("c7", "ensure of the def", "def go\n  return 0 unless @top\n  drop\n  1\nensure\n  @seen = show(@top)\nend\ndef seen = @seen", "d = %s.new; d.fill; d.go; d.seen", more: "private def show(top) = [top].last", target: "show")
add.("c8", "for", "def go\n  return 0 unless @top\n  seen = 0\n  for _ in [1, 2]\n    seen = show(@top)\n    drop\n  end\n  seen\nend", more: "private def show(top) = [top].last", target: "show")
add.("c9", "redo", "def go\n  return 0 unless @top\n  n = 0\n  [1].each do\n    n += 1\n    @seen = show(@top)\n    drop\n    redo if n < 2\n  end\n  @seen\nend", more: "private def show(top) = [top].last", target: "show")
# Reads that run later.
add.("d1", "a kept lambda reads it", "def go\n  return 0 unless @top\n  @later = -> { show(@top) }\n  1\nend", "d = %s.new; d.fill; d.go; d.late", more: "def late\n  drop\n  @later.call\nend\nprivate def show(top) = [top].last", target: "show")
add.("d2", "a kept lambda reads it, its own drop", "def go\n  return 0 unless @top\n  later = -> { show(@top) }\n  drop\n  later.call\nend", more: "private def show(top) = [top].last", target: "show")
add.("d3", "a thread reads it", "def go\n  return 0 unless @top\n  one = Thread.new { sleep 0.05; show(@top) }\n  drop\n  one.value\nend", more: "private def show(top) = [top].last", target: "show")
add.("d4", "a made method reads it", "def go\n  return 0 unless @top\n  define_singleton_method(:late) { show(@top) }\n  1\nend", "d = %s.new; d.fill; d.go; d.empty; d.late", more: "def empty = drop\nprivate def show(top) = [top].last", target: "show")
add.("d5", "a default of a hash reads it", "def go\n  return 0 unless @top\n  @memo = Hash.new { show(@top) }\n  1\nend", "d = %s.new; d.fill; d.go; d.empty; d.late", more: "def empty = drop\ndef late = @memo[1]\nprivate def show(top) = [top].last", target: "show")
# Another object reaches it by a name the text puts together.
via = ->(line) { { rest: "class BOARD\n  attr_accessor :deck\n  def clear = #{line}\nend\n" } }
other = "b = BOARD.new; d = %s.new(b); b.deck = d; d.fill; d.go"
{ "e1" => ["a computed send", "deck.send([\"dr\", \"op\"].join)"], "e2" => ["a computed writer", "%w[top].each { |one| deck.public_send(\"\#{one}=\", nil) }"], "e3" => ["a computed variable", "%w[top].each { |one| deck.instance_variable_set(\"@\#{one}\", nil) }"],
  "e4" => ["all variables", "deck.instance_variables.each { |one| deck.remove_instance_variable(one) if one.end_with?(\"p\") }"], "e5" => ["instance_exec that calls", "deck.instance_exec { drop }"], "e6" => ["instance_eval of a text", "deck.instance_eval(\"drop\")"],
  "e7" => ["initialize again", "deck.send(:initialize, self)"], "e8" => ["a module laid over it", "deck.extend(Spoil).fill"] }.each do |id, (title, line)|
  add.(id, title, back % "@board.clear", other, more: "attr_writer :top", **via.(line))
  rows.last[1] = rows.last[1].gsub("BOARD", "Board#{id.capitalize}")
end
rows.last[1] += "module Spoil\n  def fill = @top = nil\nend\n"
add.("e9", "clone and a copy hook", "def go\n  return 0 unless @top\n  dup.seen\nend\ndef seen = @top", more: "def initialize_copy(*)\n  drop\n  super\nend", target: "seen")
add.("e10", "marshal", "def go\n  return 0 unless @top\n  @top\nend", more: "def marshal_dump = []\ndef marshal_load(*) = drop\ndef self.back(one) = Marshal.load(Marshal.dump(one))")
add.("f1", "a lazy list in a variable", "def go\n  return 0 unless @top\n  late = [1].lazy\n  late = late.map { show(@top) }\n  drop\n  late.first\nend", more: "private def show(top) = [top].last", target: "show")
add.("f2", "a block that new keeps", "def go\n  return 0 unless @top\n  late = Hash.new { show(@top) }\n  drop\n  late[1]\nend", more: "private def show(top) = [top].last", target: "show")
add.("f3", "the next turn of a loop's test", "def go\n  return 0 unless @top\n  seen = 0\n  until (seen = show(@top)).nil?\n    drop\n  end\n  seen\nend", more: "private def show(top) = [top].last", target: "show")
add.("f4", "right: a block that leaves it alone", "def go\n  return 0 unless @top\n  [1, 2].map { show(@top) }.last\nend", more: "private def show(top) = [top].last", target: "show")
# Another def takes the place of one that leaves the variable alone.
still = "def tick = nil"
add.("g1", "a def on self in a method", back % "tick", "d = %s.new; d.fill; d.turn; d.go", more: "#{still}\ndef turn\n  one = self\n  def one.tick = drop\nend")
add.("g2", "a def in the class of one object", back % "tick", "d = %s.new; d.fill; d.turn; d.go", more: "#{still}\ndef turn\n  class << self\n    def tick = drop\n  end\nend")
add.("g3", "a def in a class made below", back % "tick", "d = %s.low.new; d.fill; d.go", more: "#{still}\ndef self.low = Class.new(self) { def tick = drop }")
add.("g4", "a def in instance_eval", back % "tick", "d = %s.new; d.fill; d.turn; d.go", more: "#{still}\ndef turn = instance_eval { def tick = drop }")
add.("g5", "a def in class_eval", back % "tick", "d = %s.new; d.fill; d.turn; d.go", more: "#{still}\ndef turn = self.class.class_eval { def tick = drop }")
add.("g6", "a def in a def", back % "tick", "d = %s.new; d.fill; d.turn; d.go", more: "#{still}\ndef turn = (def tick = drop)")
add.("g7", "right: nothing else defines it", back % "calm", more: "def calm = nil")
# The def that a call reaches stands in a class that no name shows.
below = ->(id, above, before = "") { "#{before}class Low#{id} < #{above}\n  def tick = drop\nend\n" }
add.("h1", "below a constant that holds it", back % "tick", "d = LowH1.new; d.fill; d.go", more: still, rest: below.("H1", "TwinH1", "TwinH1 = DeckH1\n"))
add.("h2", "below an expression", back % "tick", "d = LowH2.new; d.fill; d.go", more: still, rest: below.("H2", "[DeckH2].first"))
add.("h3", "below a condition", back % "tick", "d = LowH3.new; d.fill; d.go", more: still, rest: below.("H3", "(ENV[\"NO\"] ? Object : DeckH3)"))
add.("h4", "opened by a constant that holds it", back % "tick", more: still, rest: "TwinH4 = DeckH4\nclass TwinH4\n  def tick = drop\nend\n")
add.("h5", "the first of two defs", back % "tick", more: "if ENV[\"NO\"].nil?\n  def tick = drop\nelse\n  def tick = nil\nend")
add.("h6", "a method below calls the reader unguarded", "def go\n  return 0 unless @top\n  show_top\nend", "LowH6.new.other", more: "private def show_top = [@top].last", rest: "TwinH6 = DeckH6\nclass LowH6 < TwinH6\n  def other = show_top\nend\n", target: "show_top")
add.("h7", "right: a def of the name in another class", back % "calm", more: "def calm = nil", rest: "class ApartH7\n  def fill = @top = 1\n  def calm = @top = nil\nend\n")
one = "d = ONE%s; d.fill; d.go"
add.("h8", "a def on one object", back % "tick", one % "H8", more: still, rest: "ONEH8 = DeckH8.new\ndef ONEH8.tick = drop\n")
add.("h9", "a def in the class of one object", back % "tick", one % "H9", more: still, rest: "ONEH9 = DeckH9.new\nclass << ONEH9\n  def tick = drop\nend\n")
add.("i1", "below a list's class", back % "tick", "d = LowI1.new; d.fill; d.go", more: still, rest: below.("I1", "KindsI1::ALL[0]", "module KindsI1\n  ALL = [DeckI1].freeze\nend\n"))
add.("i2", "below a class that its own [] gives", back % "tick", "d = LowI2.new; d.fill; d.go", more: still, rest: below.("I2", "KindsI2::Any[1]", "module KindsI2\n  class Any\n    def self.[](_) = DeckI2\n  end\nend\n"))
CASES = rows.freeze
