# frozen_string_literal: true

# Instance variables that take turns: a module writes @a, a subclass writes
# @b from @a and @a from @b, so each round gives a type to one of the two
# and takes the other's. The rounds then go on from both types. Each case
# but the first two gives one of them a value that the cycle does not show.
TAG = "class Tag\n  attr_reader :at\n  def initialize(at) = @at = at\n  def self.find(at) = new(at.to_i)\n  def name = \"a\"\n  def any(x) = x\nend\n"
AUTH = "module Auth\n  def enter\n    tag = Tag.find(1)\n    @a = tag if tag.at > 0\n    true\n  end\nend\nclass Desk\n  include Auth\n  def second = (@a = Tag.find(2) unless @a)\nend\n"
LOW = "class Low < Desk\n  def edit = @b = @a.dup\n  def swap\n    @b = Tag.find(@a.at)\n    @a = @b if @b.name == \"a\"\n  end\n  def held = @a\n  def kept = @b\n"
CASES = [
  ["two that take turns", "#{TAG}#{AUTH}#{LOW}end\n", "d = Low.new; d.enter; d.edit; d.swap; d.held", "Low#held"],
  ["the other of the two", "#{TAG}#{AUTH}#{LOW}end\n", "d = Low.new; d.enter; d.edit; d.kept", "Low#kept"],
  ["a caller's value in the subclass", "#{TAG}#{AUTH}#{LOW}  def put(x) = @b = x\n  def on = @a = @b\nend\n", "d = Low.new; d.put(:s); d.on; d.held", "Low#held"],
  ["a caller's value in the module", "#{TAG}#{AUTH.sub("    true\n", "    true\n  end\n  def put(x)\n    @a = x\n")}#{LOW}  def on = @b = @a\nend\n", "d = Low.new; d.put(:s); d.on; d.kept", "Low#kept"],
  ["a class of its own on the way", "#{TAG}#{AUTH}#{LOW}  def on = @b = @a.name\n  def off = @a = @b\nend\n", "d = Low.new; d.enter; d.on; d.off; d.held", "Low#held"],
  ["a wrap on the way", "#{TAG}#{AUTH}#{LOW}  def on = @b = [@a]\n  def off = @a = @b\nend\n", "d = Low.new; d.enter; d.on; d.off; d.held", "Low#held"],
  ["a write by a name", "#{TAG}#{AUTH}#{LOW}  def put = instance_variable_set(:@a, :s)\nend\n", "d = Low.new; d.put; d.held", "Low#held"],
  ["a write in another subclass of the module", "#{TAG}#{AUTH}#{LOW}end\nclass Under < Low\n  def put = @a = :s\nend\n", "d = Under.new; d.put; d.held", "Low#held"],
  ["a write of the variable by another class of the module", "#{TAG}#{AUTH}#{LOW}end\nclass Else\n  include Auth\n  def put = @a = :s\n  def held = @a\nend\n", "d = Else.new; d.put; d.held", "Else#held"],
  ["a value of a method that a subclass overrides", "#{TAG}#{AUTH}#{LOW}  def pick = @a\n  def on = @b = pick\n  def off = @a = @b\nend\nclass Under < Low\n  def pick = :s\nend\n", "d = Under.new; d.on; d.off; d.held", "Low#held"],
  ["a value that JSON gives", "require \"json\"\n#{TAG}#{AUTH}#{LOW}  def on = @b = JSON.parse(\"[1]\").first\n  def off = @a = @b\nend\n", "d = Low.new; d.on; d.off; d.held", "Low#held"],
  ["three that take turns", "#{TAG}#{AUTH}#{LOW}  def on = @c = @b\n  def off = @a = @c\nend\nclass Under < Low\n  def put(x) = @c = x\nend\n", "d = Under.new; d.put(:s); d.off; d.held", "Low#held"]
].freeze
