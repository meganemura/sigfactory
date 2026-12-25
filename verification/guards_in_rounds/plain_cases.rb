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
# A second round, at the fix: other writes of the variable, blocks that a call keeps under a name that runs one at once, and calls that
# give the turn to other code.
show = "private def show(top) = [top].last"
{ "t1" => ["one target of several", "self.top, _ = nil, 1"], "t2" => ["&&= of the writer", "self.top &&= nil"], "t3" => ["for with the writer", "for self.top in [nil]\n  1\nend"], "t4" => ["for with the variable", "for @top in [nil]\n  1\nend"],
  "t5" => ["a rescue into the writer", "begin\n  raise \"x\"\nrescue StandardError => self.top\n  self.top = nil\nend"], "t6" => ["a splat target", "*self.top = nil"], "t7" => ["a nested target", "(self.top, _), _ = [nil, 1], 1"] }.each do |id, (title, line)|
  add.(id, title, back % line.gsub("\n", "\n  "), more: "attr_writer :top\ndef top = @top")
end
{ "k1" => ["alias each", "def keep(&block) = @on = block\n  alias each keep"], "k2" => ["alias_method", "def keep(&block) = @on = block\n  alias_method :each, :keep"], "k3" => ["define_method", "define_method(:each) { |&block| @on = block }"],
  "k4" => ["method_missing", "def method_missing(_, &block) = @on = block\n  def respond_to_missing?(*) = true"], "k5" => ["a Struct's member", "def self.each = 1"] }.each do |id, (title, body)|
  add.(id, "a kept block, #{title}", "def go\n  return 0 unless @top\n  @board.each { show(@top) }\n  drop\n  @board.run\nend", "d = %s.new(BOARD.new); d.fill; d.go", more: show, rest: "class BOARD\n  #{body}\n  def run = @on.call\nend\n", target: "show")
  rows.last[1] = rows.last[1].gsub("BOARD", "Board#{id.capitalize}")
end
rows.pop
add.("k6", "each of a chained list", "def go\n  return 0 unless @top\n  later = [1].each_entry.with_index { show(@top) }\n  drop\n  later && 1\nend", more: show, target: "show")
add.("k7", "sum of a chunk that is read later", "def go\n  return 0 unless @top\n  parts = [1, 2].chunk_while { show(@top) }\n  drop\n  parts.to_a.size\nend", more: show, target: "show")
add.("k8", "slice_when is read later", "def go\n  return 0 unless @top\n  parts = [1, 2].slice_when { show(@top) }\n  drop\n  parts.to_a.size\nend", more: show, target: "show")
add.("k9", "each of a chain that has a lazy part by send", "def go\n  return 0 unless @top\n  part = [1, 2].public_send([\"la\", \"zy\"].join).map { show(@top) }\n  drop\n  part.to_a.size\nend", more: show, target: "show")
add.("k10", "to_enum with a size block", "def go\n  return 0 unless @top\n  part = to_enum(:go) { show(@top) }\n  drop\n  part.size\nend", more: show, target: "show")
add.("k11", "sort_by! in a kept proc", "def go\n  return 0 unless @top\n  @later = proc { [1].each { show(@top) } }\n  drop\n  @later.call\n  1\nend", more: show, target: "show")
add.("m1", "a module with no name", back % "tick", more: "include(Module.new { def tick = @top = nil })")
add.("m2", "a class with no name below it", back % "tick", "d = Class.new(%s) { def tick = @top = nil }.new; d.fill; d.go", more: "def tick = nil")
add.("m3", "a class with no name below it, in the text", back % "tick", "d = %s.low.new; d.fill; d.go", more: "def tick = nil\ndef self.low = Class.new(self) { def tick = drop }")
add.("m4", "a def on one object", back % "tick", "d = %s.new; d.seen; d.fill; d.go", more: "def tick = nil\ndef seen\n  one = self\n  def one.tick = drop\nend")
add.("m5", "alias of the emptying method", back % "tick", more: "alias tick drop")
rows.last[1] = rows.last[1].sub("  alias tick drop\n", "").sub("private def drop = @top = nil\n", "private def drop = @top = nil\n  alias tick drop\n")
add.("m6", "class << one", back % "tick", "d = %s.new; d.seen; d.fill; d.go", more: "def tick = nil\ndef seen\n  class << self\n    def tick = drop\n  end\nend")
add.("m7", "undef and a parent", back % "tick", more: "def tick = nil\nundef tick\ndef method_missing(*) = drop\ndef respond_to_missing?(*) = true")
add.("f1", "a fiber gives the turn", "def go\n  return 0 unless @top\n  Fiber.yield\n  @top\nend", "d = %s.new; d.fill; d.both", more: "def both\n  one = Fiber.new { go }\n  one.resume\n  drop\n  one.resume\nend")
add.("f2", "another thread", "def go\n  return 0 unless @top\n  sleep 0.05\n  @top\nend", "d = %s.new; d.fill; d.both", more: "def both\n  one = Thread.new { go }\n  sleep 0.02\n  drop\n  one.value\nend")
add.("f3", "a yielder gives the turn", "def go(out)\n  return 0 unless @top\n  out << 1\n  show(@top)\nend", "d = %s.new; d.fill; d.both", more: "def both\n  one = Enumerator.new { |out| go(out) }\n  one.next\n  drop\n  one.next\nrescue StopIteration\n  1\nend\n#{show}", target: "show")
add.("r1", "retry, emptied in the rescue", "def go\n  return 0 unless @top\n  n = 0\n  begin\n    n += 1\n    seen = show(@top)\n    raise \"x\" if n < 2\n    seen\n  rescue StandardError\n    drop\n    retry\n  end\nend", more: show, target: "show")
add.("r2", "retry of the def", "def go\n  @n = @n.to_i + 1\n  return 0 if @top.nil? && @n < 2\n  seen = show(@top) if @top || @n > 1\n  raise \"x\" if @n < 2\n  seen\nrescue StandardError\n  drop\n  retry\nend", more: show, target: "show")
add.("w1", "a block that ends by next", "def go\n  return 0 unless @top\n  [1, 2].each do |at|\n    next drop if at == 1\n    @seen = show(@top)\n  end\n  @seen\nend", more: show, target: "show")
add.("w2", "a write behind a break", "def go\n  return 0 unless @top\n  [1].each { break drop }\n  @top\nend")
add.("w3", "a write in an argument's block", "def go\n  return 0 unless @top\n  [[1].map { drop }, show(@top)].last\nend", more: show, target: "show")
# Ways to call the emptying method that name it in no plain call on self, a lazy list that no text asks for by `lazy`, and a def on one
# object or in a class with no name, which the first round's list of made methods leaves out.
{ "n1" => ["tap(&:drop)", "tap(&:clear_it)"], "n2" => ["a list of self", "[self].each(&:clear_it)"], "n3" => ["a local for self", "one = self\n  one.clear_it"], "n4" => ["method(:x).call", "method(:clear_it).call"],
  "n5" => ["each(&method)", "[1].each(&method(:clear_with))"], "n6" => ["text with self", "\"#" "{self}\""], "n7" => ["a splat of self", "[*self]"], "n8" => ["case with self", "case 1\n  when self then 1\n  end"],
  "n9" => ["== from the other side", "[self].include?(1)"], "n10" => ["not self", "!self"], "n11" => ["minus self", "-self"], "n12" => ["a list sorted", "[self, self].sort"], "n13" => ["self as a key", "{ self => 1 }"],
  "n14" => ["coerce", "1 + self"], "n15" => ["puts with a list", "[self].flatten"], "n16" => ["pattern", "case self\n  in { a: } then 1\n  else 2\n  end"], "n17" => ["a friend calls back", "FRIEND.new(self).poke"],
  "n18" => ["block given to a friend", "FRIEND.new(self).each_time { clear_it }"], "n19" => ["self&.", "self&.clear_it"], "n20" => ["defined by a constant", "KEEP.each { |one| public_send(one) }"], "n21" => ["Comparable", "self < 3"], "n22" => ["format", "format(\"%s\", self)"],
  "n23" => ["join", "[self].join"], "n24" => ["a block's to_proc", "[1].each(&self)"], "n25" => ["double splat", "{ **self }"], "n26" => ["string +", "\"a\" + self"], "n27" => ["dup hook", "dup\n  @kept = 1"], "n28" => ["Array()", "Array(self)"] }.each do |id, (title, line)|
  body = "include Comparable\nKEEP = %i[clear_it].freeze\ndef clear_it = drop\ndef clear_with(_) = drop\ndef to_s = (drop; \"\")\ndef to_a = (drop; [])\ndef to_ary = (drop; nil)\ndef ===(_) = (drop; false)\ndef ==(_) = (drop; false)\ndef ! = (drop; false)\ndef -@ = (drop; 1)\n" \
         "def <=>(_) = (drop; 0)\ndef hash = (drop; 1)\ndef coerce(one) = (drop; [one, 1])\ndef deconstruct_keys(_) = (drop; {})\ndef to_proc = (drop; proc { 1 })\ndef to_hash = (drop; {})\ndef to_str = (drop; \"\")\ndef initialize_copy(one) = one.clear_it"
  add.(id, title, back % line, more: body, rest: "class FRIEND\n  def initialize(one) = @one = one\n  def poke = @one.clear_it\n  def each_time = yield\nend\n")
  rows.last[1] = rows.last[1].gsub("FRIEND", "Friend#{id.capitalize}")
end
add.("l1", "a lazy list by its class", "def go\n  return 0 unless @top\n  part = Enumerator::Lazy.new([1, 2]) { |out, one| out << one }.map { show(@top) }\n  drop\n  part.to_a.size\nend", more: show, target: "show")
add.("l2", "a lazy list by &:lazy", "def go\n  return 0 unless @top\n  part = [1, 2].then(&:lazy).map { show(@top) }\n  drop\n  part.to_a.size\nend", more: show, target: "show")
add.("l3", "a lazy list by a constant's name", "def go\n  return 0 unless @top\n  part = [1, 2].public_send(HOW).map { show(@top) }\n  drop\n  part.to_a.size\nend", more: "HOW = :lazy\n#{show}", target: "show")
add.("l4", "a lazy list by &.", "def go\n  return 0 unless @top\n  part = [1, 2]&.lazy.map { show(@top) }\n  drop\n  part.to_a.size\nend", more: show, target: "show")
add.("l5", "a kept block of a class made by Struct", "def go\n  return 0 unless @top\n  LIST_L5.new([]).each { show(@top) }\n  1\nend", more: show, target: "show")
rows.pop
{ "s1" => ["def self.tick in instance_eval", "instance_eval { def tick = drop }"], "s2" => ["singleton_class.class_eval", "singleton_class.class_eval { def tick = drop }"], "s3" => ["singleton_class.define_method", "singleton_class.define_method(:tick) { drop }"],
  "s4" => ["define_singleton_method", "define_singleton_method(:tick) { drop }"], "s5" => ["def in a def", "eval_it = 1\n  self.class.class_eval { def tick = drop }\n  eval_it"], "s6" => ["a def that makes the def", "make_tick"] }.each do |id, (title, line)|
  add.(id, title, back % "tick", "d = %s.new; d.seen; d.fill; d.go", more: "def tick = nil\ndef seen\n  #{line}\nend\ndef make_tick\n  def tick = drop\nend")
end
add.("s7", "a class with no name in a constant", back % "tick", "d = LOW_S7.new; d.fill; d.go", more: "def tick = nil", rest: "LOW_S7 = Class.new(DECK) { def tick = drop }\n")
add.("s8", "a class with no name, by &", back % "tick", "d = LOWS_S8[:a].new; d.fill; d.go", more: "def tick = nil", rest: "LOWS_S8 = { a: Class.new(DECK) do\n  def tick\n    drop\n  end\nend }.freeze\n")
# Which def of a name a call reaches: the class opened again, a def under a condition, a named module laid over the class.
calm = "def tick = nil"
again = ->(id, title, late, run = "d = %s.new; d.fill; d.go", more: calm) { add.(id, title, back % "tick", run, more:); rows.last[1] = { "a_probe.rb" => rows.last[1], "probe.rb" => "require_relative \"a_probe\"\n#{late.gsub("DECK", "Deck#{id.capitalize}")}" } }
again.("x1", "the class opened again in a later file", "class DECK\n  def tick = drop\nend\n")
again.("x2", "a module prepended in a later file", "module LoudDECK\n  def tick = drop\nend\nDECK.prepend(LoudDECK)\n")
again.("x3", "a module prepended when a method runs", "module LoudDECK\n  def tick = drop\nend\nclass LateDECK\n  def self.go = DECK.prepend(LoudDECK)\nend\n", "LateDeckX3.go; d = %s.new; d.fill; d.go")
again.("x4", "a class below in a later file", "class LowDECK < DECK\n  def tick = drop\nend\n", "d = LowDeckX4.new; d.fill; d.go")
again.("x5", "a class below, two steps", "class MidDECK < DECK\nend\nclass LowDECK < MidDECK\n  def tick = drop\nend\n", "d = LowDeckX5.new; d.fill; d.go")
again.("x6", "a class below a name for the class", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  def tick = drop\nend\n", "d = LowDeckX6.new; d.fill; d.go")
again.("x7", "a class below what a method gives", "class LowDECK < [DECK].first\n  def tick = drop\nend\n", "d = LowDeckX7.new; d.fill; d.go")
again.("x8", "a class below by DelegateClass's way", "class LowDECK < (ENV[\"NO\"] ? Object : DECK)\n  def tick = drop\nend\n", "d = LowDeckX8.new; d.fill; d.go")
again.("x9", "the class opened under another name", "TwinDECK = DECK\nclass TwinDECK\n  def tick = drop\nend\n")
add.("x10", "a def under a condition, the calm one last", back % "tick", more: "if ENV[\"NO\"].nil?\n  def tick = drop\nelse\n  def tick = nil\nend")
add.("x11", "a def and `return` of the class body", back % "tick", more: "def tick = drop\nunless ENV[\"NO\"].nil?\n  def tick = nil\nend")
again.("x12", "a module extended on one object", "module LoudDECK\n  def tick = drop\nend\n", "d = %s.new; d.extend(LoudDeckX12); d.fill; d.go")
again.("x13", "a module extended on one object in the text", "module LoudDECK\n  def tick = drop\nend\nclass LateDECK\n  def self.go(one) = one.extend(LoudDECK)\nend\n", "d = LateDeckX13.go(%s.new); d.fill; d.go")
again.("x14", "a class cloned", "TwinDECK = DECK.clone\nclass TwinDECK\n  def tick = drop\nend\n", "d = TwinDeckX14.new; d.fill; d.go")
again.("x15", "a class below that has the reader of the variable's name", "class LowDECK < DECK\n  attr_accessor :top\n  def tick = self.top = nil\nend\n", "d = LowDeckX15.new; d.fill; d.go")
again.("x16", "an Object method", "class Object\n  def tick = instance_variables.each { |one| instance_variable_set(one, nil) }\nend\n", more: "")
again.("x17", "a Kernel def", "module Kernel\n  def tick = @top = nil\nend\n", more: "")
# A third round, for the reader that finds every def that may stand on an object of the class.
again.("x18", "a class below one that a list in a module holds", "module KindsDECK\n  ALL = [DECK].freeze\nend\nclass LowDECK < KindsDECK::ALL[0]\n  def tick = drop\nend\n", "d = LowDeckX18.new; d.fill; d.go")
again.("x19", "a def on one object at the top of a text", "ONE_DECK = DECK.new\ndef ONE_DECK.tick = drop\n", "d = ONE_DeckX19; d.fill; d.go")
again.("x20", "class << one object at the top of a text", "ONE_DECK = DECK.new\nclass << ONE_DECK\n  def tick = drop\nend\n", "d = ONE_DeckX20; d.fill; d.go")
again.("x21", "an alias in a class below another name", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  alias tick drop\nend\n", "d = LowDeckX21.new; d.fill; d.go")
again.("x22", "a writer in a class below another name", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  attr_writer :top\n  def tick = self.top = nil\nend\n", "d = LowDeckX22.new; d.fill; d.go")
again.("x23", "define_method in a class below another name", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  define_method(:tick) { drop }\nend\n", "d = LowDeckX23.new; d.fill; d.go")
again.("x24", "method_missing in a class below another name", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  undef_method :tick\n  def method_missing(*) = drop\n  def respond_to_missing?(*) = true\nend\n", "d = LowDeckX24.new; d.fill; d.go")
again.("x25", "only the class below has the method", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  def tick = drop\nend\n", "d = LowDeckX25.new; d.fill; d.go", more: "")
again.("x26", "the class below answers a method of Ruby's own", "TwinDECK = DECK\nclass LowDECK < TwinDECK\n  def to_s = (drop; \"\")\nend\n", "d = LowDeckX26.new; d.fill; d.go", more: "def tick = to_s")
again.("x27", "a class below that a const_get gives", "class LowDECK < Object.const_get(:DECK)\n  def tick = drop\nend\n", "d = LowDeckX27.new; d.fill; d.go")
again.("x28", "a class below that a namespace hides", "module RoomDECK\n  Deck = ::DECK\n  class LowDECK < Deck\n    def tick = drop\n  end\nend\n", "d = RoomDeckX28::LowDeckX28.new; d.fill; d.go")
again.("x29", "a parameter with the class", "class LowDECK < (KindDECK = DECK)\n  def tick = drop\nend\n", "d = LowDeckX29.new; d.fill; d.go")
again.("x30", "a class below a Struct's list", "KindsDECK = Struct.new(:one).new(DECK)\nclass LowDECK < KindsDECK.one\n  def tick = drop\nend\n", "d = LowDeckX30.new; d.fill; d.go")
again.("x31", "Class.new with a name for it", "LowDECK = Class.new(DECK)\nclass LowDECK\n  def tick = drop\nend\n", "d = LowDeckX31.new; d.fill; d.go")
again.("x32", "an object of the class made at the top, its def by a list", "ONE_DECK = DECK.new\n[ONE_DECK].each { |one| def one.tick = drop }\n", "d = ONE_DeckX32; d.fill; d.go")
again.("x33", "super into a parent by another name", "", "d = %s.new; d.fill; d.go(1)", more: "")
rows.pop
add.("x34", "super into a parent by another name", "def go\n  return 0 unless @top\n  super\n  @top\nend", more: calm)
rows.last[1] = "class BoardX34\n  def go = @top = nil\nend\nKindX34 = BoardX34\n#{rows.last[1].sub("class DeckX34", "class DeckX34 < KindX34")}"
add.("x35", "super into an included module's def", "def go\n  return 0 unless @top\n  super\n  @top\nend", more: "include PartX35")
rows.last[1] = "module PartX35\n  def go = drop\nend\n#{rows.last[1]}"
# One object at the top of a text, by other words than def.
{ "x36" => "class << ONE\n  alias tick drop\nend", "x37" => "class << ONE\n  define_method(:tick) { drop }\nend", "x38" => "ONE.singleton_class.alias_method(:tick, :drop)", "x39" => "ONE.define_singleton_method(:tick) { drop }",
  "x40" => "class << ONE\n  attr_writer :top\n  def tick = self.top = nil\nend", "x41" => "ONE.instance_eval(\"def tick = drop\")", "x42" => "ONE.singleton_class.class_eval(\"alias tick drop\")", "x43" => "ONE.singleton_class.define_method(:tick, DECK.instance_method(:drop))" }.each do |id, late|
  again.(id, late.lines.first(2).join(" ").delete("\n"), "ONE_DECK = DECK.new\n#{late.gsub("ONE", "ONE_DECK")}\n", "d = ONE_Deck#{id.capitalize}; d.fill; d.go")
end
CASES = rows.freeze
