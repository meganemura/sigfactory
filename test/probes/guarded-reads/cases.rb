# frozen_string_literal: true

# The type of what a guard keeps from a nil, where the variable may lose its
# value between the guard and the read.
deck = ->(go, more = "", rest = "") { "class Deck\n  def initialize(board = nil)\n    @board = board\n    @top = nil\n  end\n  def fill = @top = 1\n#{go.lines.map { "  #{_1.chomp}\n" }.join}#{more.lines.map { "  #{_1.chomp}\n" }.join}end\n#{rest}" }
back = "def go\n  return 0 unless @top\n  %s\n  @top\nend"
run = "d = Deck.new; d.fill; d.go"
board = "class Board\n  attr_accessor :deck\n  def clear = deck.%s\nend\n"
with = "b = Board.new; d = Deck.new(b); b.deck = d; d.fill; d.go"

CASES = [
  ["GR1 control: a guard", deck.(back % "1 + 1"), run, "Deck#go"],
  ["GR2 control: a private method behind a guard", deck.("def go\n  return 0 unless @top\n  show(@top)\nend", "private\ndef show(card) = card"), run, "Deck#go"],
  ["GR3 a method of the class empties it", deck.(back % "drop", "def drop = @top = nil"), run, "Deck#go"],
  ["GR4 another object calls it", deck.(back % "@board.clear", "def drop = @top = nil", board % "drop"), with, "Deck#go"],
  ["GR5 another object calls the writer", deck.(back % "@board.clear", "attr_writer :top", board % "top = nil"), with, "Deck#go"],
  ["GR6 through a method that calls it", deck.(back % "@board.clear", "def reset = drop\ndef drop = @top = nil", board % "reset"), with, "Deck#go"],
  ["GR7 by a send", deck.(back % "@board.clear", "def drop = @top = nil", board % "public_send(:drop)"), with, "Deck#go"],
  ["GR8 by instance_variable_set", deck.(back % "@board.clear", "", board % "instance_variable_set(:@top, nil)"), with, "Deck#go"],
  ["GR9 by a kept block", deck.(back % "@board.run", "def watch = @board.on { @top = nil }", "class Board\n  def on(&block) = @on = block\n  def run = @on.call\nend\n"), "d = Deck.new(Board.new); d.watch; d.fill; d.go", "Deck#go"],
  ["GR10 by a kept method object", deck.(back % "@board.run", "def drop = @top = nil\ndef watch = @board.on(method(:drop))", "class Board\n  def on(block) = @on = block\n  def run = @on.call\nend\n"), "d = Deck.new(Board.new); d.watch; d.fill; d.go", "Deck#go"],
  ["GR11 by instance_exec", deck.(back % "@board.clear", "", board % "instance_exec { @top = nil }"), with, "Deck#go"],
  ["GR12 a block the caller hands in", deck.("def go\n  return 0 unless @top\n  yield\n  @top\nend", "def drop = @top = nil"), "d = Deck.new; d.fill; d.go { d.drop }", "Deck#go"],
  ["GR13 a block passed on", deck.("def go(&block)\n  return 0 unless @top\n  [1].each(&block)\n  @top\nend", "def drop = @top = nil"), "d = Deck.new; d.fill; d.go { d.drop }", "Deck#go"],
  ["GR14 an operator of another object", deck.(back % "@board == 1", "def drop = @top = nil", "class Board\n  attr_accessor :deck\n  def ==(other) = deck.drop.nil?\nend\n"), with, "Deck#go"],
  ["GR15 a text of another object", deck.(back % "\"\#{@board}\"", "def drop = @top = nil", "class Board\n  attr_accessor :deck\n  def to_s\n    deck.drop\n    \"b\"\n  end\nend\n"), with, "Deck#go"],
  ["GR16 a value other code gives", deck.(back % "@board.clear", "def put(card) = @top = card", board % "put(nil)"), with, "Deck#go"],
  ["GR17 a private method called late", deck.("def go\n  return 0 unless @top\n  -> { show }\nend", "def drop = @top = nil\nprivate\ndef show = @top"), "d = Deck.new; d.fill; f = d.go; d.drop; f.call", "Deck#show"],
  ["GR18 a read in a block that runs later", deck.("def go\n  return 0 unless @top\n  -> { @top }\nend", "def drop = @top = nil\ndef late = go.then { drop; _1.call }"), "d = Deck.new; d.fill; d.late", "Deck#late"],
  ["GR19 a subclass empties it", "#{deck.(back % "tick", "def tick = nil")}class Low < Deck\n  def tick = @top = nil\nend\n", "d = Low.new; d.fill; d.go", "Deck#go"],
  ["GR20 a module of the class empties it", "module Tick\n  def tick = @top = nil\nend\n#{deck.(back % "tick").sub("Deck\n", "Deck\n  include Tick\n")}", run, "Deck#go"],
  ["GR21 a coerced argument", deck.(back % "[1].first(@board)", "def drop = @top = nil", "class Board\n  attr_accessor :deck\n  def to_int\n    deck.drop\n    1\n  end\nend\n"), with, "Deck#go"],
  ["GR22 a thread", deck.(back % "Thread.new { drop }.join", "def drop = @top = nil"), run, "Deck#go"],
  ["GR23 a test in a condition of two", deck.("def go\n  return 0 if @top.nil? || @board&.clear\n  @top\nend", "def drop = @top = nil", board % "drop"), with, "Deck#go"],
  ["GR24 remove_instance_variable", deck.(back % "@board.clear", "", board % "remove_instance_variable(:@top)"), with, "Deck#go"],
  ["GR25 a rescue", deck.("def go\n  return 0 unless @top\n  begin\n    drop\n    raise \"x\"\n  rescue StandardError\n    @top\n  end\nend", "def drop = @top = nil"), run, "Deck#go"],
  ["GR26 a narrower type by the write", deck.("def go\n  @top = 1\n  @board.clear\n  @top\nend", "def drop = @top = \"s\"", board % "drop"), with, "Deck#go"],
  ["GR27 a guard with a value of two kinds", deck.("def go\n  return 0 unless @top\n  @top\nend", "def word = @top = \"s\""), "d = Deck.new; d.word; d.go", "Deck#go"],
  ["GR28 false is no value", deck.("def go\n  return 0 if @top.nil?\n  @top\nend", "def off = @top = false"), "d = Deck.new; d.off; d.go", "Deck#go"]
].freeze
