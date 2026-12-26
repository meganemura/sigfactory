# frozen_string_literal: true

# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def that takes a changed collection apart in a block is held whole. A
# new literal it writes to an instance variable says nothing of that
# collection, so the write keeps its type: FW1 to FW5 are the ones that gain
# one. In the others the variable also gets a value of a collection, or its
# elements change.
HELD = <<~RUBY
  class Item
    def names = @names ||= ["a"]
  end
  class Cart
    def initialize = fill(Item.new)
    def value = @value
RUBY
BODY = ->(*lines, more: nil) { "#{HELD}  private def fill(item)\n#{lines.map { "    #{_1}\n" }.join}    kept = [1]\n    kept << nil\n    [kept].each { |(k)| @last = k }\n  end\n#{more}end\n" }
CASES = [
  ["FW1 a flag", BODY.("@value = false"), "Cart.new.value", "Cart#value"],
  ["FW2 an empty hash", BODY.("@value = {}"), "Cart.new.value", "Cart#value"],
  ["FW3 an empty list", BODY.("@value = []"), "Cart.new.value", "Cart#value"],
  ["FW4 a new Hash with a block", BODY.("@value = Hash.new { raise }"), "Cart.new.value", "Cart#value"],
  ["FW5 a hash another method fills", BODY.("@value = {}", more: "  def add = @value[:a] = 1\n"), "c = Cart.new; c.add; c.value", "Cart#value"],
  ["FW6 an element of a filled list", BODY.("@value = []", more: "  def add = @value << 1 << nil\n  def last = @value.last\n"), "c = Cart.new; c.add; c.last", "Cart#last"],
  ["FW7 a flag and an element on one line", BODY.("@value = false; @value = item.names.last"), "Cart.new.value", "Cart#value"],
  ["FW8 a flag and an element later", BODY.("@value = 1", more: "  def pick = @value = Item.new.names.first\n"), "c = Cart.new; c.pick; c.value", "Cart#value"],
  ["FW9 a flag and an element in the same def", BODY.("@value = 1", "@value = item.names.first"), "Cart.new.value", "Cart#value"],
  ["FW10 a flag and a multiple write", BODY.("@value = 1; @value, @other = item.names.first, 2"), "Cart.new.value", "Cart#value"],
  ["FW11 a flag and an or-write", BODY.("@value = nil; @value ||= item.names.first"), "Cart.new.value", "Cart#value"],
  ["FW12 a list with an element", BODY.("@value = [item.names.first]", more: "  def add = @value << 1\n  def last = @value.last\n"), "c = Cart.new; c.add; c.last", "Cart#last"],
  ["FW13 a Hash with a default from the list", BODY.("@value = Hash.new(item.names)", more: "  def pick = @value[:a].last\n"), "Cart.new.pick", "Cart#pick"],
  ["FW14 a Hash of the project's own", BODY.("@value = Hash.new").sub("class Cart\n", "class Cart\n  class Hash\n    def self.new = 5\n  end\n"), "Cart.new.value", "Cart#value"],
  ["FW15 the value of the write read again", BODY.("@other = (@value = [])", "@other << 1", "@first = @other.first", more: "  def first = @first\n"), "Cart.new.first", "Cart#first"]
].freeze
