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

C2 = CHANGE
CASES = [
  bare.("control one read", "#{C2}a.size"),
  bare.("control own reader of a number", "#{C2}b = o.box.plain; a.size + b", "  def plain = 1\n"),
  bare.("alias to_a", "#{C2}[*o.box].last", "  def inside = @l\n  alias to_a inside\n"),
  bare.("alias_method to_a", "#{C2}[*o.box].last", "  def inside = @l\n  alias_method :to_a, :inside\n"),
  bare.("attr_reader to_a", "#{C2}[*o.box].last", "  def initialize(l) = @to_a = l\n  attr_reader :to_a\n"),
  bare.("def_delegator to_a", "#{C2}[*o.box].last", "  require \"forwardable\"\n  extend Forwardable\n  def_delegator :@l, :to_a\n"),
  bare.("def_delegators to_ary", "#{C2}_b, c = o.box; c", "  require \"forwardable\"\n  extend Forwardable\n  def_delegators :@l, :to_ary, :size\n"),
  bare.("define_method to_a", "#{C2}[*o.box].last", "  define_method(:to_a) { @l }\n"),
  bare.("define_method computed", "#{C2}[*o.box].last", "  define_method([\"to\", \"a\"].join(\"_\")) { @l }\n"),
  bare.("method_missing", "#{C2}[*o.box].last", "  def method_missing(name, *a, &b) = @l.public_send(name, *a, &b)\n  def respond_to_missing?(*) = true\n"),
  bare.("method_missing asked", "#{C2}o.box.last", "  def method_missing(name, *a, &b) = @l.public_send(name, *a, &b)\n  def respond_to_missing?(*) = true\n"),
  bare.("singleton to_a", "#{C2}b = o.box; [*b].last", "", "class Src\n  def box\n    l = @l\n    @box.define_singleton_method(:to_a) { l }\n    @box\n  end\nend\n"),
  bare.("Enumerable renamed", "#{C2}o.box.to_a.last", "  Listed = Enumerable\n  include Listed\n  def each(&b) = @l.each(&b)\n"),
  bare.("Enumerable by send", "#{C2}o.box.to_a.last", "  def each(&b) = @l.each(&b)\n", "Box.send(:include, Enumerable)\n"),
  bare.("Enumerable by class_eval", "#{C2}o.box.to_a.last", "  def each(&b) = @l.each(&b)\n", "Box.class_eval { include Enumerable }\n"),
  bare.("Enumerable by a text", "#{C2}o.box.to_a.last", "  def each(&b) = @l.each(&b)\n", "Box.class_eval(\"include Enumerable\")\n"),
  bare.("Enumerable by extend", "#{C2}o.box.extend(Enumerable).to_a.last", "  def each(&b) = @l.each(&b)\n"),
  bare.("Enumerable first", "#{C2}o.box.first", "  include Enumerable\n  def each(&b) = @l.each(&b)\n"),
  bare.("Enumerable in a module", "#{C2}o.box.max_by { 1 }", "  include Listing\n", "").then { |n, f, *r| [n, f.merge("src.rb" => "module Listing\n  include Enumerable\n  def each(&b) = @l.each(&b)\nend\n" + f["src.rb"]), *r] },
  bare.("yields the list", "#{C2}o.box.visit { |l| return l.last }; 1", "  def visit = yield(@l)\n"),
  bare.("yields each", "#{C2}o.box.visit { |e| return e }; 1", "  def visit = @l.each { |e| yield e }\n"),
  bare.("hands each a block", "#{C2}o.box.visit { |e| return e }; 1", "  def visit(&b) = @l.each(&b)\n"),
  bare.("gives an element", "#{C2}o.box.top", "  def top = @l.last\n"),
  bare.("gives a hash with it", "#{C2}o.box.both.fetch(:k).last", "  def both = { k: @l }\n"),
  bare.("another object with it", "#{C2}o.box.other.inner.last", "  def other = Box.new(@l)\n"),
  bare.("tap", "#{C2}o.box.tap { |b| return b.inner.last }; 1"),
  bare.("instance_exec", "#{C2}o.box.instance_exec { @l.last }"),
  bare.("instance_eval", "#{C2}o.box.instance_eval { inner.last }"),
  bare.("a pattern by a class", "#{C2}case o.box; when Box then o.box.inner.last; end"),
  bare.("a proc of it", "#{C2}o.box.later.call.last", "  def later = -> { @l }\n"),
  bare.("an enumerator of it", "#{C2}o.box.to_enum(:visit).to_a.last", "  def visit = @l.each { |e| yield e }\n"),
  bare.("a class made by Data", "#{C2}Row.new(l: o.items).l.last", "", "Row = Data.define(:l)\n"),
  bare.("Data taken apart", "#{C2}case o.row; in { l: } then l.last; end", "", "Row = Data.define(:l)\nclass Src\n  def row = Row.new(l: @l)\nend\n"),
  bare.("Data class taken apart", "#{C2}case o.row; in { l: } then l.last; end", "", "class Row < Data.define(:l)\nend\nclass Src\n  def row = Row.new(l: @l)\nend\n"),
  bare.("Struct splat", "#{C2}[*o.row].first.last", "", "Row = Struct.new(:l)\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("Struct class splat", "#{C2}[*o.row].first.last", "", "class Row < Struct.new(:l)\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("Struct taken apart", "#{C2}m, = *o.row; m.last", "", "class Row < Struct.new(:l)\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("subclass of Array", "#{C2}o.row.last", "", "class Row < Array\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("SimpleDelegator", "#{C2}o.row.last", "", "require \"delegate\"\nclass Row < SimpleDelegator\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("DelegateClass", "#{C2}o.row.last", "", "require \"delegate\"\nclass Row < DelegateClass(Array)\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("class made of Array", "#{C2}o.row.last", "", "Over = Class.new(Array)\nclass Row < Over\nend\nclass Src\n  def row = Row.new(@l)\nend\n"),
  bare.("constant in another file", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\nend\n").then { |n, f, *r| [n, f.merge("names.rb" => "require_relative \"src\"\nTHE = [:Name].freeze\n", "sets.rb" => "require_relative \"names\"\nTHE.each { |one| Two.const_set(one, [1]) }\n", "probe.rb" => f["probe.rb"].sub("\"src\"", "\"sets\"")), *r] },
  bare.("constant by class_eval", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\nend\nTwo.module_eval(\"Name = [1]\")\n"),
  bare.("constant by a target", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\nend\nTwo::Name, OTHER = [1], 2\n"),
  bare.("constant by for", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\n  for Name in [[1]] do end\nend\n"),
  bare.("constant by const_missing", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\n  KEPT = [1]\n  def self.const_missing(_) = KEPT\nend\n"),
  bare.("constant by an alias", "a = Two::Name; a << 'x'; Two::Name.last", "", "module One\n  class Name\n  end\nend\nmodule Two\n  singleton_class.alias_method(:put, :const_set)\n  put(:Name, [1])\nend\n"),
  bare.("lambda made", "#{C2}f = o.method(:items); f.call.last"),
  bare.("binding", "#{C2}o.box.scope.local_variable_get(:l).last", "  def scope = (l = @l; binding)\n"),
  bare.("object of a send", "#{C2}b = o.public_send(:box); b.inner.last"),
  bare.("compare", "#{C2}b = o.box; (b == 1 || b).inner.last"),
  bare.("handed as an argument", "#{C2}Q.of([o.box])", "", "class Q\n  def self.of(b) = b.first.inner.last\nend\n"),
  bare.("handed by a keyword", "#{C2}Q.of(b: o.box)", "", "class Q\n  def self.of(b:) = b.inner.last\nend\n"),
  bare.("changed in a call by a keyword", "Q.fill(b: o.box); o.items.last", "", "class Q\n  def self.fill(b:) = b.inner << 'x'\nend\n"),
  bare.("changed in a call by an argument", "Q.fill(o.box); o.items.last", "", "class Q\n  def self.fill(b) = b.inner << 'x'\nend\n"),
  bare.("changed by a keyword list", "Q.fill(b: o.items); o.items.last", "", "class Q\n  def self.fill(b:) = b << 'x'\nend\n"),
  bare.("changed by a keyword list of lists", "Q.fill(b: [o.items]); o.items.last", "", "class Q\n  def self.fill(b:) = b.first << 'x'\nend\n"),
  bare.("changed by a keyword splat", "Q.fill(**{ b: o.items }); o.items.last", "", "class Q\n  def self.fill(b:) = b << 'x'\nend\n")
].freeze
