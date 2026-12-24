# frozen_string_literal: true

# A def changes a list, and reads the same list again through an object whose class does not say
# that it hands out a list, or through a name that is a class elsewhere.
SRC = "class Src\n  attr_reader :box\n  def initialize = (@l = [1]; @box = Box.new(@l))\n  def items = @l\n  def quiet = @l\nend\n"
SIG = "class Src\n  attr_reader box: Box\n  def items: () -> ::Array[::Integer]\n  def quiet: () -> void\nend\n"
BOX = "class Box\n  def initialize(l) = @l = l\n  def inner = @l\n%send\n"
BOX_SIG = "class Box\n%s  def initialize: (::Array[::Integer]) -> void\n  def inner: () -> ::Array[::Integer]\n%send\n"

shop = lambda do |name, body, box: "", mixed: "", box_sig: "", extra: "", extra_sig: ""|
  [name, { "src.rb" => format(BOX, box) + SRC + extra, "sig/src.rbs" => format(BOX_SIG, mixed, box_sig) + SIG + extra_sig,
           "probe.rb" => "require_relative \"src\"\nclass Q\n  def go(f = false)\n    o = Src.new\n#{body.split("; ").map { "    #{_1}\n" }.join}  end\nend\n" }, "Q.new.go", "Q#go"]
end

EACH = { box: "  include Enumerable\n  def each(&b) = @l.each(&b)\n", mixed: "  include ::Enumerable[::Integer]\n", box_sig: "  def each: () { (::Integer) -> void } -> untyped\n" }.freeze
REG = "class Reg\n%s  def self.list = (@list ||= [1])\n  def self.each(&b) = list.each(&b)\nend\n"
REG_SIG = "class Reg\n  extend ::Enumerable[::Integer]\n  def self.list: () -> ::Array[::Integer]\n  def self.each: () { (::Integer) -> void } -> untyped\nend\n"

# The variable of a class holds the changed list, and goes on in a literal or an argument.
KEEPS = "class Q\n  def initialize = @l = [1]\n  def add = @l << 'x'\n  def same(v) = v\n  def end_of(v) = v.last\n  def keyed(k:) = k\n  def go = (%s)\nend\n"
KEEPS_SIG = "class Q\n  def same: [T] (T) -> T\nend\n"
held = ->(body) { ["kept, #{body}", { "probe.rb" => format(KEEPS, body), "sig/q.rbs" => KEEPS_SIG }, "Q.new.then { |q| q.add; q.go }", "Q#go"] }

# The same with no signature of the author's, so that the rounds decide each type.
bare = lambda do |name, body, box = "", extra = ""|
  files = { "src.rb" => format(BOX, box) + SRC + extra, "probe.rb" => "require_relative \"src\"\nclass Q\n  def go(f = false)\n    o = Src.new\n#{body.split("; ").map { "    #{_1}\n" }.join}  end\nend\n" }
  ["bare, #{name}", files, "Q.new.go", "Q#go"]
end
CHANGE = "a = o.items; a << 'x'; "

A = "a = o.items; a << 'x'; "
L = "::Array[::Integer]"
ROWS = {
  "yields the list" => ["o.box.visit { |l| return l.last }; 1", { box: "  def visit = yield(@l)\n", box_sig: "  def visit: () { (#{L}) -> void } -> void\n" }],
  "yields each" => ["r = 0; o.box.visit { |e| r = e }; r", { box: "  def visit(&b) = @l.each(&b)\n", box_sig: "  def visit: () { (::Integer) -> void } -> void\n" }],
  "gives an element" => ["o.box.top", { box: "  def top = @l.last\n", box_sig: "  def top: () -> ::Integer\n" }],
  "gives a hash with it" => ["o.box.both.fetch(:k).last", { box: "  def both = { k: @l }\n", box_sig: "  def both: () -> ::Hash[::Symbol, #{L}]\n" }],
  "gives a record with it" => ["o.box.both[:k].last", { box: "  def both = { k: @l }\n", box_sig: "  def both: () -> { k: #{L} }\n" }],
  "gives a tuple with it" => ["o.box.both.first.last", { box: "  def both = [@l]\n", box_sig: "  def both: () -> [#{L}]\n" }],
  "another object" => ["o.box.other.inner.last", { box: "  def other = Box.new(@l)\n", box_sig: "  def other: () -> Box\n" }],
  "a lambda" => ["o.box.later.call.last", { box: "  def later = -> { @l }\n", box_sig: "  def later: () -> ^() -> #{L}\n" }],
  "a class it extends" => ["o.box.kind.last", { box: "  def kind = (Reg.keep(@l); Reg)\n", box_sig: "  def kind: () -> singleton(Reg)\n", extra: "class Reg\n  def self.keep(l) = @l = l\n  def self.last = @l.last\nend\n", extra_sig: "class Reg\n  def self.keep: (#{L}) -> void\n  def self.last: () -> ::Integer\nend\n" }],
  "an interface" => ["o.box.seen.last", { box: "  def seen = @l\n", box_sig: "  def seen: () -> _Last\n", extra_sig: "interface _Last\n  def last: () -> ::Integer\nend\n" }],
  "a type alias" => ["o.box.seen.last", { box: "  def seen = @l\n", box_sig: "  type list = #{L}\n  def seen: () -> list\n" }],
  "a generic class" => ["o.box.seen.top", { box: "  def seen = Held.new(@l)\n", box_sig: "  def seen: () -> Held[::Integer]\n", extra: "class Held\n  def initialize(l) = @l = l\n  def top = @l.last\nend\n", extra_sig: "class Held[T]\n  def initialize: (::Array[T]) -> void\n  def top: () -> T\nend\n" }],
  "a class below" => ["o.box.low.last", { box: "  def low = Low.new(@l)\n", box_sig: "  def low: () -> Top\n", extra: "class Top\nend\nclass Low < Top\n  def initialize(l) = @l = l\n  def last = @l.last\n  def to_a = @l\nend\nclass Top\n  def last = 1\nend\n", extra_sig: "class Top\n  def last: () -> ::Integer\nend\nclass Low < Top\n  def initialize: (#{L}) -> void\nend\n" }],
  "a class below that is a list" => ["(b = o.box.low; b.is_a?(Enumerable) ? b.to_a.last : 1)", { box: "  def low = Low.new(@l)\n", box_sig: "  def low: () -> Top\n", extra: "class Top\nend\nclass Low < Top\n  include Enumerable\n  def initialize(l) = @l = l\n  def each(&b) = @l.each(&b)\nend\n", extra_sig: "class Top\nend\nclass Low < Top\n  include ::Enumerable[::Integer]\n  def initialize: (#{L}) -> void\n  def each: () { (::Integer) -> void } -> untyped\nend\n" }],
  "a class below, matched" => ["(b = o.box.low; case b; when Low then b.first; else 1; end)", { box: "  def low = Low.new(@l.reverse)\n", box_sig: "  def low: () -> Top\n", extra: "class Top\nend\nclass Low < Top\n  include Enumerable\n  def initialize(l) = @l = l\n  def each(&b) = @l.each(&b)\nend\n", extra_sig: "class Top\nend\nclass Low < Top\n  include ::Enumerable[::Integer]\n  def initialize: (#{L}) -> void\n  def each: () { (::Integer) -> void } -> untyped\nend\n" }]
}.freeze
CASES = ROWS.flat_map { |name, (body, more)| [shop.("#{name}, changed", "#{A}#{body}", **more), shop.("#{name}, control", body, **more)] }.freeze
