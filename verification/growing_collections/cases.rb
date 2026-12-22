# A collection that a class makes itself and changes later: ways its class,
# its answers, or what a chain made from it can change that the rule of
# SIGFACTORY_GROWING_COLLECTIONS=1 may miss. Run with the switch off and on.
#
#   SIGFACTORY_GROWING_COLLECTIONS=1 bundle exec bin/probe PATH/cases.rb
box = ->(body, start = "[]") { "class Box\n  def initialize; @xs = #{start}; end\n#{body.gsub(/^/, "  ")}\nend\n" }
bag = "class Bag\n  def <<(x) = self\n  def count = \"s\"\n  def unshift(x) = self\n  def first = 9\nend\n"
loud = "module Loud\n  def count = \"s\"\nend\n"
go = ->(name, body, start = "[]", expr: "Box.new.go", target: "Box#go", before: "", after: "") { [name, before + box.(body, start) + after, expr, target] }
CASES = [
  # A chain that passes through a number or a text and makes a list again.
  go.("scalar chain: size.times.map", "def go\n  @xs << 1\n  @xs.size.times.map { 1 }.unshift(\"s\").first\nend"),
  go.("scalar chain: join.split", "def go\n  @xs << 1\n  @xs.join(\",\").split(\",\").unshift(5).first\nend"),
  go.("scalar chain: a local of join.split", "def go\n  @xs << 1\n  parts = @xs.join(\",\").split(\",\")\n  parts.unshift(5)\n  parts.first\nend"),
  go.("scalar chain: a variable of join.split", "def go\n  @xs << 1\n  @ys = @xs.join(\",\").split(\",\")\n  @ys.unshift(5)\n  @ys.first\nend"),
  go.("scalar chain: size.digits", "def go\n  @xs << 1\n  @xs.size.digits.unshift(\"s\").first\nend"),
  go.("scalar chain: a private method's parameter", "def go\n  @xs << 1\n  add(@xs.join(\",\").split(\",\"))\nend\nprivate def add(list)\n  list.unshift(5)\n  list.first\nend"),
  # A method that a store does not touch, replaced on the one object.
  go.("the one object: extend", "def go\n  @xs.extend(Loud)\n  @xs.count\nend", before: loud),
  go.("the one object: def on it", "def go\n  @xs << 1\n  def @xs.count = \"s\"\n  @xs.count\nend"),
  go.("the one object: define_singleton_method", "def go\n  @xs.define_singleton_method(:count) { \"s\" }\n  @xs.count\nend"),
  go.("the one object: class << it", "def go\n  @xs << 1\n  class << @xs\n    def count = \"s\"\n  end\n  @xs.count\nend"),
  go.("the one object: instance_eval", "def go\n  @xs.instance_eval { def count = \"s\" }\n  @xs.count\nend"),
  go.("the one object: extend from outside", "attr_reader :xs\ndef go = @xs.count", expr: "b = Box.new; Hand.new.go(b); b.go", before: loud, after: "class Hand\n  def go(b) = b.xs.extend(Loud)\nend\n"),
  go.("the one object: send(:extend)", "def go\n  @xs << 1\n  @xs.send(:extend, Loud)\n  @xs.count\nend", before: loud),
  # Two writes of one variable on one line.
  go.("one line: a list or nil", "def set(on)\n  on ? @xs = [1] : @xs = nil\n  nil\nend\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs", expr: "b = Box.new; b.set(false); b.go"),
  ["one line: a list and then nil, no other write", "class Box\n  def set\n    @xs = [1]; @xs = nil\n    1\n  end\n  def add\n    @xs << 1\n    nil\n  end\n  def initialize = set\n  def go = @xs\nend\n", "Box.new.go", "Box#go"],
  go.("one line: a list or a number", "def set(on)\n  on ? @xs = [1] : @xs = 5\n  nil\nend\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs", expr: "b = Box.new; b.set(false); b.go"),
  # A break gives a call another value than its name says.
  go.("break: count gives a list", "def go\n  @xs << 1\n  ys = @xs.count { |x| break [1] }\n  return 0 unless ys.is_a?(Array)\n  ys.unshift(\"s\")\n  ys.first\nend"),
  go.("break: each gives another list", "def go\n  @xs << 1\n  ys = @xs.each { |x| break [1] }\n  ys.unshift(\"s\")\n  ys.first\nend"),
  # A private method filled by a call the class does not write.
  go.("filled elsewhere: instance_eval in another class", "def go\n  found = []\n  walk(found)\nend\nprivate def walk(found)\n  found.unshift(\"s\")\n  found.first\nend", expr: "Hand.new.go(Box.new)", target: "Box#walk", after: "class Hand\n  def go(b) = b.instance_eval { walk([1]) }\nend\n"),
  go.("filled elsewhere: a class, not a list, by instance_eval", "def go\n  found = []\n  walk(found)\nend\nprivate def walk(found)\n  found << 1\n  found.count\nend", expr: "Hand.new.go(Box.new)", target: "Box#walk", before: bag, after: "class Hand\n  def go(b) = b.instance_eval { walk(Bag.new) }\nend\n"),
  go.("filled elsewhere: define_method", "def go\n  found = []\n  walk(found)\nend\ndefine_method(:other) { walk(Bag.new) }\nprivate def walk(found)\n  found << 1\n  found.count\nend", expr: "Box.new.other", target: "Box#walk", before: bag),
  go.("filled elsewhere: alias", "def go\n  found = []\n  walk(found)\nend\nprivate def walk(found)\n  found << 1\n  found.count\nend\nalias other walk\npublic :other", expr: "Box.new.other(Bag.new)", target: "Box#walk", before: bag),
  go.("filled elsewhere: class_eval outside", "def go\n  found = []\n  walk(found)\nend\nprivate def walk(found)\n  found << 1\n  found.count\nend", expr: "Box.new.other", target: "Box#walk", before: bag, after: "Box.class_eval do\n  def other = walk(Bag.new)\nend\n"),
  # A variable written from elsewhere.
  go.("written elsewhere: instance_variable_set", "def add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; Hand.new.go(b); b.go", before: bag, after: "class Hand\n  def go(b) = b.instance_variable_set(:@xs, Bag.new)\nend\n"),
  # A store under a name the lists of stores do not hold.
  go.("other store: a set's add", "def go\n  @xs << 1\n  s = @xs.map { 1 }.to_set\n  s.delete(1)\n  s.add(\"s\")\n  s.first\nend"),
  go.("other store: a set's merge", "def go\n  @xs << 1\n  s = @xs.map { 1 }.to_set\n  s.delete(1)\n  s.merge([\"s\"])\n  s.first\nend"),
  go.("other store: a list's fill in a chain", "def go\n  @xs << 1\n  @xs.map { 1 }.fill(\"s\").first\nend"),
  go.("other store: flatten! of a row", "def go\n  @xs << 1\n  @xs.map { [1] }.each { |r| r[0] = \"s\" }.first.first\nend"),
  # A chain that starts at a literal beside the collection.
  go.("a literal beside: [@xs.count]", "def go\n  @xs << 1\n  [@xs.count].unshift(\"s\").first\nend"),
  go.("a literal beside: a splat", "def go\n  @xs << 1\n  [*1..2].unshift(\"s\").first\nend"),
  # A block's value, an index, a default.
  go.("default block: fetch", "def go\n  @xs << 1\n  @xs.fetch(9) { [1] }.unshift(\"s\").first\nend"),
  go.("default block: a hash's delete", "def go\n  @xs[:a] = 1\n  row = @xs.delete(:z) { [1] }\n  row.unshift(\"s\")\n  row.first\nend", "{}"),
  go.("a hash's default proc", "def go\n  @xs.default_proc = proc { |h, k| h[k] = [1] }\n  @xs[:a].unshift(\"s\")\n  @xs[:a].first\nend", "{}"),
  # Controls: what the switch is for.
  go.("control: count", "def go\n  @xs << \"s\"\n  @xs.count\nend"),
  go.("control: a hash's size", "def go\n  @xs[:a] = 1\n  @xs.size\nend", "{}")
].freeze
