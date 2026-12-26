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

CASES = [
  bare.("control, one read", "#{CHANGE}a.size"),
  bare.("control, an object beside", "#{CHANGE}b = [o.box]; b.size + a.size"),
  bare.("an Enumerable", "#{CHANGE}o.box.to_a.last", "  include Enumerable\n  def each(&b) = @l.each(&b)\n"),
  bare.("to_a", "#{CHANGE}[*o.box].last", "  def to_a = @l\n"),
  bare.("to_ary", "#{CHANGE}_b, c = o.box; c", "  def to_ary = @l\n"),
  bare.("to_ary in a block", "#{CHANGE}[o.box].each { |_b, c| return c }; 1", "  def to_ary = @l\n"),
  bare.("each in a for", "#{CHANGE}r = 0; for e in o.box do r = e end; r", "  def each(&b) = @l.each(&b)\n"),
  bare.("deconstruct", "#{CHANGE}o.box => [_b, c]; c", "  def deconstruct = @l\n"),
  bare.("deconstruct_keys", "#{CHANGE}o.box => { l: }; l.last", "  def deconstruct_keys(_) = { l: @l }\n"),
  bare.("its reader", "#{CHANGE}o.box.inner.last"),
  bare.("the list by its reader", "a = o.box.inner; a << 'x'; o.items.last"),
  bare.("its reader in a block", "#{CHANGE}o.box.then { |b| b.inner }.last"),
  bare.("its reader in a loop", "#{CHANGE}[o.box].each { |b| return b.inner.last }; 1"),
  bare.("its reader by name", "#{CHANGE}[o.box].flat_map(&:inner).last"),
  bare.("its reader by a send", "#{CHANGE}o.box.public_send(:inner).last"),
  bare.("its reader by a method object", "#{CHANGE}o.box.method(:inner).call.last"),
  bare.("its reader as a proc", "#{CHANGE}[1].map(&o.box).last", "  def to_proc = ->(_) { @l.last }\n"),
  bare.("its variable", "#{CHANGE}o.box.instance_variable_get(:@l).last"),
  bare.("its reader through another method", "#{CHANGE}Q.of(o.box)", "", "class Q\n  def self.of(b) = b.inner.last\nend\n"),
  bare.("a class that is a list", "a = Reg.list; a << 'x'; Reg.to_a.last", "", format(REG, "  extend Enumerable\n")),
  bare.("a class whose own object is a list", "a = Reg.list; a << 'x'; Reg.to_a.last", "", format(REG, "  class << self\n    include Enumerable\n  end\n")),
  bare.("a class that keeps a list", "a = Reg.list; a << 'x'; k = [Reg]; k.first.list.last", "", format(REG, "")),
  bare.("a class that keeps a list, by its name", "a = Reg.list; a << 'x'; Reg.list.last", "", format(REG, "")),
  bare.("a constant with the name of a class", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\n  Name = [1]\nend\n"),
  bare.("a constant set by a call", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\nend\nTwo.const_set(:Name, [1])\n"),
  shop.("an Enumerable", "a = o.items; a << 'x'; o.box.to_a.last", **EACH),
  shop.("an Enumerable asked for its least", "a = o.items; a.push('x').shift; o.box.first", **EACH),
  shop.("a class above is Enumerable", "a = o.items; a << 'x'; o.box.to_a.last", **EACH, extra: "class Sub < Box\nend\n", extra_sig: "class Sub < Box\nend\n"),
  shop.("to_a", "a = o.items; a << 'x'; [*o.box].last", box: "  def to_a = @l\n", box_sig: "  def to_a: () -> ::Array[::Integer]\n"),
  shop.("to_ary", "a = o.items; a << 'x'; _b, c = o.box; c", box: "  def to_ary = @l\n", box_sig: "  def to_ary: () -> [::Integer, ::Integer]\n"),
  shop.("each in a for", "a = o.items; a << 'x'; r = 0; for e in o.box do r = e end; r", box: "  def each(&b) = @l.each(&b)\n", box_sig: "  def each: () { (::Integer) -> void } -> untyped\n"),
  shop.("deconstruct", "a = o.items; a << 'x'; o.box => [_b, c]; c", box: "  def deconstruct = @l\n", box_sig: "  def deconstruct: () -> [::Integer, ::Integer]\n"),
  shop.("its own reader", "a = o.items; a << 'x'; o.box.inner.last"),
  shop.("its own reader, first", "a = o.box.inner; a << 'x'; o.items.last"),
  shop.("its reader in a block", "a = o.items; a << 'x'; o.box.then { |b| b.inner }.last"),
  shop.("its reader by name", "a = o.items; a << 'x'; [o.box].flat_map(&:inner).last"),
  shop.("its reader by a send", "a = o.items; a << 'x'; o.box.public_send(:inner).last"),
  shop.("its variable", "a = o.items; a << 'x'; o.box.instance_variable_get(:@l).last"),
  shop.("a method that says nothing of its value", "a = o.quiet; a << 'x'; o.items.last"),
  shop.("a method that says nothing, wrapped", "a = [o.quiet].first; a << 'x'; o.items.last"),
  shop.("a class that is a list", "Reg.list << 'x'; Reg.to_a.last", extra: format(REG, "  extend Enumerable\n"), extra_sig: REG_SIG),
  shop.("a class that is a list, on its own object", "a = Reg.list; a << 'x'; Reg.to_a.last", extra: format(REG, "  class << self\n    include Enumerable\n  end\n"), extra_sig: REG_SIG),
  shop.("a class that is a list, handed", "a = Reg.list; a << 'x'; k = Reg; k.to_a.last", extra: format(REG, "  extend Enumerable\n"), extra_sig: REG_SIG),
  shop.("a constant with the name of a class", "a = Two::Name; a << 'x'; Two::Name.last",
    extra: "module One\n  class Name\n  end\nend\nmodule Two\n  Name = [1]\nend\n", extra_sig: "module One\n  class Name\n  end\nend\nmodule Two\n  Name: ::Array[::Integer]\nend\n"),
  shop.("a constant set by a call", "a = Two::Name; a << 'x'; Two::Name.last",
    extra: "module One\n  class Name\n  end\nend\nmodule Two\nend\nTwo.const_set(:Name, [1])\n", extra_sig: "module One\n  class Name\n  end\nend\nmodule Two\n  Name: ::Array[::Integer]\nend\n"),
  *["{ k: @l }", "[@l]", "{ k: @l }[:k].last", "[@l].first.last", "{ k: @l }.values.first.last", "x = { k: @l }; x[:k].last", "x = [@l]; x.first.last", "(@l || []).last", "(@l && @l).last",
    "same(@l).last", "same(same(@l)).last", "end_of(@l)", "keyed(k: @l)", "keyed(k: @l).last", "Array(@l).last", "[0].push(*@l).last", "[[1]].push(@l).last.last", "[[1], @l].last.last",
    "[[1], @l].flatten.last", "[[1], @l].sum([]).last", "{ a: [1], k: @l }.fetch(:k).last", "[@l, 2]", "@l.last || 1", "{ k: @l.last }", "{ @l => 1 }.keys.first.last", "[1].zip(@l)", "[1] + @l", "([1] + @l).last"].map(&held)
].freeze
