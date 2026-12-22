# A second round against the rule of SIGFACTORY_GROWING_COLLECTIONS=1, at the
# head that asks where a store lands: a value stored in a collection and then
# changed through it under a second name, and an object that gets a method of
# its own from code whose self is the object.
#
#   SIGFACTORY_GROWING_COLLECTIONS=1 bundle exec bin/probe PATH/second_cases.rb
box = ->(body, start = "[]") { "class Box\n  def initialize; @xs = #{start}; end\n#{body.gsub(/^/, "  ")}\nend\n" }
loud = "module Loud\n  def count = \"s\"\nend\n"
go = ->(name, body, start = "[]", expr: "Box.new.go", target: "Box#go", before: "", after: "") { [name, before + box.(body, start) + after, expr, target] }
spoil = "def spoil = @xs.last.unshift(\"s\")\n"
CASES = [
  # The def stores in the collection alone, and what it calls stores in the value.
  go.("rooted: a local, changed by another method", "#{spoil}def go\n  row = [1]\n  @xs << row\n  spoil\n  row.first\nend"),
  go.("rooted: a mapped local, changed by another method", "#{spoil}def go\n  row = [1, 2].map { |x| x + 1 }\n  @xs << row\n  spoil\n  row.first\nend"),
  go.("rooted: a public method's own list, changed by another method", "#{spoil}def rows = [1, 2].map { |x| x + 1 }\ndef go\n  row = rows\n  @xs << row\n  spoil\n  row.first\nend"),
  go.("rooted: a block that is called back", "def each_last = yield(@xs.last)\ndef go\n  row = [1]\n  @xs << row\n  each_last { |r| r.unshift(\"s\") }\n  row.first\nend"),
  go.("rooted: changed by another class", "attr_reader :xs\ndef go(hand)\n  row = [1]\n  @xs << row\n  hand.go(self)\n  row.first\nend", expr: "Box.new.go(Hand.new)", after: "class Hand\n  def go(b) = b.xs.last.unshift(\"s\")\nend\n"),
  go.("rooted: a hash's value", "def spoil = @xs[:a].unshift(\"s\")\ndef go\n  row = [1]\n  @xs[:a] = row\n  spoil\n  row.first\nend", "{}"),
  go.("rooted: a hash merged in", "def spoil = @xs[:a].unshift(\"s\")\ndef go\n  row = [1]\n  @xs.merge!(a: row)\n  spoil\n  row.first\nend", "{}"),
  go.("rooted: a list of lists added", "#{spoil}def go\n  rows = [[1]]\n  @xs.concat(rows)\n  spoil\n  rows.first.first\nend"),
  # Read once under the name that is stored, and again under another.
  go.("read once: a second local of one list", "def go\n  row = [1]\n  same = row\n  @xs << same\n  @xs.last.unshift(\"s\")\n  row.first\nend"),
  go.("read once: both locals written at once", "def go\n  row = same = [1]\n  @xs << same\n  @xs.last.unshift(\"s\")\n  row.first\nend"),
  go.("read once: a parameter and its local", "def go = add([1])\nprivate def add(row)\n  same = row\n  @xs << same\n  @xs.last.unshift(\"s\")\n  row.first\nend"),
  go.("read once: itself", "def go\n  row = [1]\n  same = row.itself\n  @xs << same\n  @xs.last.unshift(\"s\")\n  row.first\nend"),
  go.("read once: a pattern", "def go\n  row = [1]\n  row => same\n  @xs << same\n  @xs.last.unshift(\"s\")\n  row.first\nend"),
  go.("read once: a list of one", "def go\n  row = [1]\n  held = [row]\n  @xs << held\n  @xs.last.first.unshift(\"s\")\n  row.first\nend"),
  # The value of an `||=` on an element.
  go.("index write: the old value", "def fill\n  @xs[:a] = \"s\"\n  nil\nend\ndef go = (@xs[:a] ||= [1]).first", "{}", expr: "b = Box.new; b.fill; b.instance_variable_get(:@xs)[:a] = [\"s\"]; b.go"),
  go.("index write: and then a store", "def go\n  (@xs[:a] ||= [1]).unshift(\"s\")\n  row = (@xs[:a] ||= [1])\n  row.first\nend", "{}"),
  # Code whose self is the list gives the list a method of its own.
  go.("own method: extend in class Array", "def go\n  @xs << 1\n  @xs.loud!\n  @xs.count\nend", before: loud, after: "class Array\n  def loud! = extend(Loud)\nend\n"),
  go.("own method: extend in class Array, from outside", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", before: loud, after: "class Array\n  def loud! = extend(Loud)\nend\nclass Hand\n  def go(b) = b.xs.loud!\nend\n"),
  go.("own method: class << self in class Array", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", after: "class Array\n  def loud!\n    class << self\n      def count = \"s\"\n    end\n  end\nend\nclass Hand\n  def go(b) = b.xs.loud!\nend\n"),
  go.("own method: def self. in class Array", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", after: "class Array\n  def loud!\n    def self.count = \"s\"\n  end\nend\nclass Hand\n  def go(b) = b.xs.loud!\nend\n"),
  go.("own method: extend in Object", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", before: loud, after: "class Object\n  def loud! = extend(Loud)\nend\nclass Hand\n  def go(b) = b.xs.loud!\nend\n"),
  go.("own method: method(:extend)", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", before: loud, after: "class Hand\n  def go(b) = b.xs.method(:extend).call(Loud)\nend\n"),
  go.("own method: extend_object", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Loud.put(b.xs); b.go", before: "module Loud\n  def count = \"s\"\n  def self.put(list) = extend_object(list)\nend\n"),
  go.("own method: bind_call", "attr_reader :xs\ndef add\n  @xs << 1\n  nil\nend\ndef go = @xs.count", expr: "b = Box.new; b.add; Hand.new.go(b); b.go", before: loud, after: "class Hand\n  def go(b) = Kernel.instance_method(:extend).bind_call(b.xs, Loud)\nend\n"),
  # The class itself answers otherwise.
  go.("class Array's own count", "def go\n  @xs << 1\n  @xs.count\nend", after: "class Array\n  def count = \"s\"\nend\n"),
  go.("a module prepended to Array", "def go\n  @xs << 1\n  @xs.count\nend", before: loud, after: "Array.prepend(Loud)\n"),
  # Controls.
  go.("control: count beside a class of the app", "def go\n  @xs << \"s\"\n  @xs.count\nend", before: loud),
  go.("control: a value that is not read again", "def go\n  row = [1]\n  @xs << row\n  @xs.count\nend")
].freeze
