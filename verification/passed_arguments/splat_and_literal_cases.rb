# frozen_string_literal: true
# Attacks on ac7de6b41: self as an argument, calls with a splat, literals on a doubted line, blocks that keep self, keywords from C.
HELD = "\n  private\n\n  def held(item) = item\nend\n"
box = ->(two, more = "") { "class Box\n  def one = held(1)\n#{two.gsub(/^(?=.)/, "  ")}\n#{HELD}#{more}" }
note = ->(body) { "module Ledger\n  def self.go(x = Order.new) = x.pay\n  def self.note(item) = item\n  private_class_method :note\n  class << self\n    def way(x) = note(x)\n  end\nend\n#{body}" }
take = "class Taker\n  def self.take(item) = new.send(:keep, item)\n  def call(item) = keep(item)\n\n  private\n\n  def keep(item) = item\nend\n"
C = {}
C["control own call"] = [box.("def two = 2"), "Box.new.one", "Box#held(item)"]
# self passed on: inside one class, so that the callee is private
own = ->(t, more = "") { "class Order\n#{t.gsub(/^(?=.)/, "  ")}\n\n  private\n\n  def keep(item) = item\nend\n#{more}" }
C["control self"] = [own.("def pay = keep(self)"), "Order.new.pay", "Order#keep(item)"]
dsl = "class Dsl\n  def method_missing(name, *, &block) = \"dsl\".instance_exec(&block)\n  def respond_to_missing?(*) = true\nend\n"
%w[each find_each step fetch each_pair upto].each { |n| C["self in #{n} by method_missing"] = [own.("def pay(d = Dsl.new)\n  got = nil\n  me = self\n  d.#{n} { got = me.send(:keep, self) }\n  got\nend\ndef pay2(d = Dsl.new)\n  d.#{n} { Order.new.hand(self) }\nend\ndef hand(x) = keep(x)\n"), "Order.new.pay2", "Order#keep(item)"] && [dsl + own.("def pay2(d = Dsl.new)\n  d.#{n} { $b.hand(self) }\nend\ndef hand(x) = x.then { _1 }\ndef pay = keep(self)\ndef pay3(d = Dsl.new)\n  keep2(d)\nend\ndef keep2(d)\n  b = binding_free\n  d.#{n} { b.call(self) }\nend\ndef binding_free = method(:keep)\n"), "Order.new.pay3", "Order#keep(item)"] }
C["self in each of a DSL, on self's method"] = ["class Order\n  def self.pay(d = Dsl.new)\n    d.each { Order.keep(self) }\n  end\n\n  def self.keep(item) = item\n  private_class_method def self.hold(item) = item\n  def self.two(d = Dsl.new) = d.each { Order.send(:hold, self) }\n  def self.three = hold(self)\nend\n#{dsl}", "Order.two", "Order.hold(item)"]
C["self in a def of a class method below"] = [own.("def self.pay = new.send(:keep, self)\ndef two = keep(self)"), "Order.pay", "Order#keep(item)"]
C["self that itself gives"] = [own.("def pay = keep(\"a\".itself)\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
C["self of a tap receiver"] = [own.("def pay = keep(Object.new.tap { 1 })\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
C["self of an untyped receiver"] = [own.("def pay(x = [1]) = keep(x.each { 1 })\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
C["self in a def in a def"] = [own.("def pay(o = Object.new)\n  me = self\n  o.define_singleton_method(:go) { me.send(:keep, self) }\n  o.go\nend\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
C["self in a singleton def"] = [own.("def pay(o = +\"s\")\n  def o.go(m) = m.call(self)\n  o.go(method(:keep))\nend\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
C["self or another"] = [own.("def pay(x = nil) = keep(x || self)"), "Order.new.pay(3)", "Order#keep(item)"]
C["self in instance_exec of a list"] = [own.("def pay = [1].each { |n| return n.instance_exec(method(:keep)) { |m| m.call(self) } }\ndef two = keep(self)"), "Order.new.pay", "Order#keep(item)"]
# splats
sp = ->(defn, calls) { "class Box\n#{calls.gsub(/^(?=.)/, "  ")}\n\n  private\n\n  #{defn}\nend\n" }
C["splat control"] = [sp.("def stow(size, *rest) = size", "def one(rest = []) = stow(1, *rest)"), "Box.new.one", "Box#stow(size)"]
C["splat, the second place"] = [sp.("def stow(size, unit) = unit", "def one(rest = [:u]) = stow(1, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
C["splat ahead"] = [sp.("def stow(size, *rest) = size", "def one(rest = [:u]) = stow(*rest, 1)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(size)"]
C["splat, an optional ahead of a required"] = [sp.("def stow(size = 1, unit) = unit", "def one(rest = []) = stow(:u, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
C["splat, optional after"] = [sp.("def stow(size, unit = 1) = unit", "def one(rest = [:u]) = stow(1, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
C["keyword splat into a place"] = [sp.("def stow(size) = size", "def one(o = { a: 1 }) = stow(**o)\ndef two = stow(1)"), "Box.new.one", "Box#stow(size)"]
C["keyword splat into the second place"] = [sp.("def stow(size, unit = 1) = unit", "def one(o = { a: 1 }) = stow(1, **o)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
C["keyword behind"] = [sp.("def stow(label: 1, **rest) = label", "def one(o = { label: :o }) = stow(**o, label: 1)"), "Box.new.one", "Box#stow(label)"]
C["keyword ahead"] = [sp.("def stow(label: 1, **rest) = label", "def one(o = { label: :o }) = stow(label: 1, **o)"), "Box.new.one", "Box#stow(label)"]
C["keyword between"] = [sp.("def stow(label: 1, **rest) = label", "def one(o = { label: :o }) = stow(**{}, label: 1, **o)"), "Box.new.one", "Box#stow(label)"]
C["keyword by a computed key"] = [sp.("def stow(label: 1, **rest) = label", "def one(k = :label) = stow(**{}, label: 1, k => :o)"), "Box.new.one", "Box#stow(label)"]
C["keyword by a string key"] = [sp.("def stow(label: 1, **rest) = label", "def one = stow(**{}, label: 1, \"label\": :o)"), "Box.new.one", "Box#stow(label)"]
C["a keyword splat, a second keyword"] = [sp.("def stow(size, label: 1, **) = label", "def one(o = { label: :o }) = stow(1, **o)\ndef two = stow(1, label: 2)"), "Box.new.one", "Box#stow(label)"]
C["send with a splat"] = [sp.("def stow(size, *rest) = size", "def one(rest = []) = send(:stow, :s, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(size)"]
C["two on one line"] = [sp.("def stow(size, *rest) = size", "def one(rest = [:u]) = [stow(1, *rest), stow(*rest, 1)].last\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(size)"]
C["forwarding"] = [sp.("def stow(size, *rest) = rest.first", "def one(...) = stow(1, ...)\ndef two = stow(1, 2)"), "Box.new.one(:x)", "Box#stow(rest)"]
C["forwarding, second"] = [sp.("def stow(size, unit) = unit", "def one(...) = stow(1, ...)\ndef two = stow(1, 2)"), "Box.new.one(:x)", "Box#stow(unit)"]
C["new with a splat"] = ["class Pack\n  attr_reader :size, :unit\n  def initialize(size, unit)\n    @size = size\n    @unit = unit\n  end\n  def self.two = new(1, 2)\n  def self.one(r = [:x]) = new(1, *r)\nend\n", "Pack.one.unit", "Pack#initialize(unit)"]
C["new with a splat ahead"] = ["class Pack\n  attr_reader :size, :unit\n  def initialize(size, unit)\n    @size = size\n    @unit = unit\n  end\n  def self.two = new(1, 2)\n  def self.one(r = [:x]) = new(*r, 1)\nend\n", "Pack.one.size", "Pack#initialize(size)"]
C["a trailing required place"] = [sp.("def stow(size, *rest, unit) = unit", "def one(rest = [:u]) = stow(1, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
C["a splat of a nil"] = [sp.("def stow(size, unit = nil) = unit", "def one(rest = :z) = stow(1, *rest)\ndef two = stow(1, 2)"), "Box.new.one", "Box#stow(unit)"]
# literals on a doubted line
C["literal twice"] = [sp.("def stow(label: 1) = label", "def one\n  n = 1\n  2.times { n = :s }\n  stow(label: 1, label: n)\nend"), "Box.new.one", "Box#stow(label)"]
C["literal, doubted local"] = [sp.("def stow(size, label: 1) = size", "def one\n  n = 1\n  2.times { n = :s }\n  stow(n, label: 1)\nend"), "Box.new.one", "Box#stow(size)"]
C["literal string changed"] = [sp.("def stow(size) = size", "def one\n  n = 1\n  2.times { n = :s }\n  stow(\"a\"); stow(n)\nend"), "Box.new.one", "Box#stow(size)"]
C["literal by send"] = [sp.("def stow(size) = size", "def one\n  n = 1\n  2.times { n = :s }\n  send(:stow, n); stow(1)\nend"), "Box.new.one", "Box#stow(size)"]
C["literal, a parameter in an array"] = [sp.("def stow(size) = size", "def one\n  n = 1\n  2.times { n = :s }\n  [1, n].map { stow(_1) }.last\nend"), "Box.new.one", "Box#stow(size)"]
# keywords from C
C["method_missing with a keyword"] = ["class Box\n  def one = method_missing(:a, item: 1)\n\n  private\n\n  def method_missing(name, item:) = item\n  def respond_to_missing?(*) = true\nend\n", "Box.new.thing(item: \"s\")", "Box#method_missing(item)"]
C["exception with a keyword"] = ["class Boom < StandardError\n  def self.one = exception(\"a\", item: 1)\n  def self.exception(text, item:) = ($got = item) && new(text)\n  private_class_method :exception\nend\nclass Q\n  def go\n    raise Boom, \"m\", item: \"s\"\n  rescue Boom\n    $got\n  end\nend\n", "Q.new.go", "Boom.exception(item)"]
C["respond_to_missing with a keyword"] = ["class Box\n  def one = coerce(1, item: 1)\n\n  private\n\n  def coerce(o, item: 2) = [item, item]\nend\n", "Box.new.one", "Box#coerce(o)"]
C["each with a keyword"] = ["class Box\n  include Enumerable\n  def one = each(item: 1) { 1 }\n  def each(item:) = yield(item)\n  private :each\nend\n", "Box.new.to_a(item: \"s\").first", "Box#each(item)"]
# blocks that keep self
C["block of a method_missing runner"] = ["#{dsl.sub("\"dsl\"", "Low.new")}class Low\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\nclass Top\n  def go = Dsl.new.each { held(:odd) }\nend\n", "Top.new.go", "Low#held(item)"]
C["block of a computed runner"] = ["class Dsl\n  define_method([\"ea\", \"ch\"].join) { |&block| Low.new.instance_exec(&block) }\nend\nclass Low\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\nclass Top\n  def go = Dsl.new.each { held(:odd) }\nend\n", "Top.new.go", "Low#held(item)"]
C["block handed on as a value"] = ["class Low\n  def one = held(1)\n  def run(&b) = instance_exec(&b)\n\n  private\n\n  def held(item) = item\nend\nclass Top\n  def go = Low.new.run { held(:odd) }\nend\n", "Top.new.go", "Low#held(item)"]
C["block kept by an iterator"] = ["class Low\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\nclass Top\n  def go = [1].each_with_object([]) { |n, l| l << proc { held(:odd) } }.map { |b| Low.new.instance_exec(&b) }.last\nend\n", "Top.new.go", "Low#held(item)"]
C["Data block calls"] = ["Line = Data.define(:sku) do\n  def self.held(item) = item\n  private_class_method :held\n  held(1)\n  def self.two = held(1)\n  define_method(:three) { self.class.send(:held, :odd) }\nend\n", "Line.new(sku: 1).three", "Line.held(item)"]
C["class_methods calls below"] = ["module Turn\n  module ClassMethods\n    def go = held(:odd)\n  end\n  def self.included(b) = b.extend(ClassMethods)\nend\nclass Low\n  include Turn\n  def self.held(item) = item\n  private_class_method :held\n  def self.one = held(1)\nend\n", "Low.go", "Low.held(item)"]
CASES = C.map { |n, (s, x, t)| [n, s, x, t.sub(/#initialize\((\w+)\)/, "#\\1").sub(/\(.*/, "")] }.freeze
