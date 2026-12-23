# frozen_string_literal: true

# [name, source, run-time expression, target], for bin/probe. A def that takes a changed collection apart in a
# block is held whole. These look for a new literal in such a def whose variable gets a type that leaves out its value.
HELD = <<~RUBY
  class Item
    def names = @names ||= ["a"]
  end
  class Cart
    def initialize = fill(Item.new)
    def value = @value
RUBY
BODY = lambda do |*lines, more: "", head: "", top: ""|
  "#{top}#{HELD}#{head}  private def fill(item)\n#{lines.map { "    #{_1}\n" }.join}    kept = [1]\n    kept << nil\n    [kept].each { |(k)| @last = k }\n  end\n#{more}end\n"
end
LAST = "  def last = @value.last\n"
AT = "  def at = @value[:a]\n"
CASES = [
  ["G0 control flag", BODY.("@value = 1"), "Cart.new.value", "Cart#value"],
  ["G0b control list", BODY.("@value = []"), "Cart.new.value", "Cart#value"],
  # The list or the hash gets elements in the held def, and another write names elements.
  ["G1 list filled here and written there", BODY.("@value = []", "@value << \"s\"", more: "#{LAST}  def reset = @value = [1]\n"), "Cart.new.last", "Cart#last"],
  ["G2 list filled here and there", BODY.("@value = []", "@value << \"s\"", more: "#{LAST}  def add = @value << 1\n"), "Cart.new.last", "Cart#last"],
  ["G3 hash filled here and written there", BODY.("@value = {}", "@value[:a] = \"s\"", more: "#{AT}  def reset = @value = { a: 1 }\n"), "Cart.new.at", "Cart#at"],
  ["G4 hash filled here and there", BODY.("@value = {}", "@value[:a] = \"s\"", more: "#{AT}  def add = @value[:a] = 1\n"), "Cart.new.at", "Cart#at"],
  ["G5 list filled through a local", BODY.("@value = []", "other = @value", "other << \"s\"", more: "#{LAST}  def add = @value << 1\n"), "Cart.new.last", "Cart#last"],
  ["G6 list filled by a call", BODY.("@value = []", "put(@value)", more: "#{LAST}  def add = @value << 1\n  private def put(list) = list << \"s\"\n"), "Cart.new.last", "Cart#last"],
  ["G7 list filled in the block", BODY.("@value = []", "[kept = [2]].each { |(k)| @value << k.to_s }", more: "#{LAST}  def add = @value << 1\n"), "Cart.new.last", "Cart#last"],
  ["G8 hash default changed", BODY.("@value = {}", "@value.default = \"s\"", more: "#{AT}  def add = @value[:b] = 1\n"), "Cart.new.at", "Cart#at"],
  ["G9 new Hash with a block of texts", BODY.("@value = Hash.new { |h, k| h[k] = \"s\" }", more: "#{AT}  def add = @value[:b] = 1\n"), "Cart.new.at", "Cart#at"],
  ["G10 list by a reader", BODY.("@value = []", more: "#{LAST}  def add = @value << 1\n") + "class Out\n  def go(cart) = cart.value << \"s\"\nend\n", "c = Cart.new; c.add; Out.new.go(c); c.last", "Cart#last"],
  ["G11 a flag in the element", BODY.("@value = []", "@value.push(@flag = item.names.first)", more: LAST), "Cart.new.last", "Cart#last"],
  # Other writes of the variable.
  ["G12 or-write on the next line", BODY.("@value = nil", "@value ||= item.names.first"), "Cart.new.value", "Cart#value"],
  ["G13 write in the block", BODY.("@value = 1", "[item.names].each { |(n)| @value = n }"), "Cart.new.value", "Cart#value"],
  ["G14 write by a target", BODY.("@value = 1", "[\"s\"].each { |n| @value, _ = n, 1 }"), "Cart.new.value", "Cart#value"],
  ["G15 write by for", BODY.("@value = 1", "for @value in item.names do end"), "Cart.new.value", "Cart#value"],
  ["G16 write by rescue", BODY.("@value = nil", "begin; raise \"x\"; rescue => @value; end"), "Cart.new.value", "Cart#value"],
  ["G17 write by a pattern", BODY.("@value = 1", "item.names => [value]", "@value = value"), "Cart.new.value", "Cart#value"],
  ["G18 write by name", BODY.("@value = 1", "instance_variable_set(:@value, item.names.first)"), "Cart.new.value", "Cart#value"],
  ["G19 write by operator", BODY.("@value = 1", "@value += 0.5"), "Cart.new.value", "Cart#value"],
  ["G20 write by and", BODY.("@value = 1", "@value &&= item.names.first"), "Cart.new.value", "Cart#value"],
  ["G21 rescue on one line", BODY.("@value = 1; begin; raise \"x\"; rescue => @value; end"), "Cart.new.value", "Cart#value"],
  ["G22 for on one line", BODY.("@value = 1; for @value in item.names do end"), "Cart.new.value", "Cart#value"],
  ["G23 literal that starts above another write", BODY.("@value = {", "}; @value = item.names.first"), "Cart.new.value", "Cart#value"],
  ["G24 other write that ends below", BODY.("@value = 1; @value = [item.names,", "  1].first"), "Cart.new.value", "Cart#value"],
  ["G25 write inside a literal's place", BODY.("@value = (@value = item.names.first; 1)"), "Cart.new.value", "Cart#value"],
  ["G26 two classes on one line", "#{BODY.("@other = 1")}class Shelf; def initialize = (@value = 1); def value = @value; end; class Rack < Shelf; def initialize = (@value = Item.new.names.first); end\n", "Rack.new.value", "Shelf#value"],
  ["G27 above by a class below", BODY.("@value = 1") + "class Low < Cart\n  def low = @value = Item.new.names.first\nend\n", "c = Low.new; c.low; c.value", "Cart#value"],
  ["G28 below by the class above", BODY.("@value = 1", head: "").sub("class Cart\n", "class Up\n  def up = @value = Item.new.names.first\nend\nclass Cart < Up\n"), "c = Cart.new; c.up; c.value", "Cart#value"],
  # A name that is another value here.
  ["G29 a Hash with a new of its own", BODY.("@value = Hash.new", top: "class Hash\n  def self.new(*) = 5\nend\n"), "Cart.new.value", "Cart#value"],
  ["G30 a Hash of a module around", "module Shop\n  class Hash\n    def initialize = @a = 1\n  end\n#{BODY.("@value = Hash.new")}end\n", "Shop::Cart.new.value", "Shop::Cart#value"],
  ["G31 a Hash of a mixin", BODY.("@value = Hash.new", head: "  include Kinds\n", top: "module Kinds\n  class Hash\n    def self.new = 5\n  end\nend\n"), "Cart.new.value", "Cart#value"],
  ["G32 a Hash by another write", BODY.("@value = Hash.new", top: "class Cart\n  Hash = Struct.new(:a)\nend\n"), "Cart.new.value", "Cart#value"],
  ["G33 a Hash that breaks", BODY.("@value = [1].each { break 5 }"), "Cart.new.value", "Cart#value"],
  ["G34 a Hash with break in a new", BODY.("@value = Hash.new { 1 }", more: AT), "Cart.new.at", "Cart#at"],
  ["G35 a new Hash with a method's block", BODY.("@value = Hash.new(&item.method(:to_s))", more: AT), "Cart.new.at", "Cart#at"],
  # Reads after a change of the class of value in place.
  ["G36 a text changed in place", BODY.("@value = +\"a\"", "@value << \"b\""), "Cart.new.value", "Cart#value"],
  ["G37 a text", BODY.("@value = \"a\""), "Cart.new.value", "Cart#value"],
  ["G38 nil alone", BODY.("@value = nil", more: "  def set = @value = 1\n"), "c = Cart.new; c.set; c.value", "Cart#value"],
  ["G39 unset", BODY.("@value = 1 if item.names.empty?"), "Cart.new.value", "Cart#value"],
  ["G40 not run", BODY.("return if item.names.any?", "@value = 1"), "Cart.new.value", "Cart#value"],
  ["G41 def's own value", BODY.("@value = {}").sub("    [kept].each { |(k)| @last = k }\n", "    [kept].each { |(k)| @last = k }\n    @value = {}\n    @value[:a] = kept.last\n    @value\n").sub("private def fill", "def fill"), "Cart.new.fill(Item.new)", "Cart#fill"],
  ["G42 list handed on and filled", BODY.("@value = []", "Box.keep(@value)", more: "#{LAST}  def add = @value << 1\n", top: "class Box\n  def self.keep(list) = @kept = list\n  def self.put = @kept << \"s\"\nend\n"), "c = Cart.new; c.add; Box.put; c.last", "Cart#last"],
  ["G43 concat", BODY.("@value = []", "@value.concat(item.names)", more: "#{LAST}  def add = @value << 1\n"), "Cart.new.last", "Cart#last"],
  ["G44 replace", BODY.("@value = [] ", "@value.replace(item.names)", more: "#{LAST}  def reset = @value = [1, 2]\n"), "Cart.new.last", "Cart#last"],
  ["G45 merge!", BODY.("@value = {}", "@value.merge!(a: \"s\")", more: "#{AT}  def reset = @value = { a: 1 }\n"), "Cart.new.at", "Cart#at"],
  ["G46 each over the list", BODY.("@value = []", "@value << \"s\"", more: "  def all = @value.map { |one| one }\n  def reset = @value = [1]\n"), "Cart.new.all", "Cart#all"],
  ["G47 hash from the elements", BODY.("@value = {}", "item.names.each { |n| @value[n] = n }", more: "  def keys = @value.keys\n  def reset = @value = { 1 => 2 }\n"), "Cart.new.keys", "Cart#keys"],
  ["G48 the value alone of two", BODY.("@value = {}", "@value[:a] = \"s\"", more: "  def reset = @value = { a: 1 }\n"), "Cart.new.value", "Cart#value"],
  ["G49 the list alone of two", BODY.("@value = []", "@value << \"s\"", more: "  def reset = @value = [1]\n"), "Cart.new.value", "Cart#value"]
].freeze
