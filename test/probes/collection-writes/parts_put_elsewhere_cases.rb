# frozen_string_literal: true

# A part of a collection put under another name by a multiple write, a global,
# a constant, an attribute, or a default, and changed there: the collection
# holds the part still. In each form the element read at the end is not what
# the checker's type of the collection says.
TUPLE = "a = { k: 2.5 }.each_with_index.to_a.fetch(0)"
form = ->(name, first, change, last, run = "Q.new.run") { [name, "class Q\n  def hold = yield\n  def run\n    #{first}\n    #{change.gsub("; ", "\n    ")}\n    #{last}\n  end\nend\n", run, "Q#run"] }
tuple = ->(name, change) { form.("tuple: #{name}", TUPLE, change, "a[0][0]") }
list = ->(name, change) { form.("list: #{name}", "a = [[1]]", change, "a[0][0]", "($b = nil; Q.new.run)") }
flat = ->(name, change) { form.("flat: #{name}", "a = [1]", change, "a[0]", "($b = nil; Q.new.run)") }
above = lambda do |name, parameters, given|
  [name, "class P\n  def low(*a, **k)\n    x = a.first || k.values.first\n    x.shift\n  end\nend\nclass Q < P\n  def run = low(#{given})\n  private def low(#{parameters})\n    " \
         "a = 7.5.divmod(2)\n    super\n    a.first\n  end\nend\n", "Q.new.run", "Q#run"]
end
CASES = [
  tuple.("control, a multiple write", "b, _ = a; b.first"),
  tuple.("control, a size kept in a global", "$n = a.size"),
  tuple.("a multiple write", "b, _ = a; b.shift"),
  tuple.("a multiple write in brackets", "(b, *), = [a]; b.shift"),
  tuple.("the rest of a multiple write", "b, *c = a.reverse; c[0].shift"),
  tuple.("a multiple write of values_at", "b, = a.values_at(0); b.shift"),
  tuple.("a multiple write to a variable", "@b, _ = a; @b.shift"),
  tuple.("a multiple write to a global", "$b, _ = a; $b.shift"),
  tuple.("a multiple write to an attribute", "o = Struct.new(:v).new; o.v, _ = a; o.v.shift"),
  tuple.("a multiple write to a place", "h = []; h[0], _ = a; h[0].shift"),
  tuple.("a multiple write of a condition", "b, _ = (true ? a : []); b.shift"),
  tuple.("two writes", "b, _ = a; c = b; c.shift"),
  tuple.("a multiple write, changed in a block", "b, _ = a; hold { b.shift }"),
  tuple.("a multiple write, changed by a name", "b, _ = a; b.then(&:shift)"),
  tuple.("a for", "for b in a do b.shift if b.is_a?(Array) end"),
  tuple.("a global", "$b = a[0]; $b.shift"),
  tuple.("a class variable", "@@b = a[0]; @@b.shift"),
  tuple.("an attribute, or", "o = Struct.new(:v).new; o.v ||= a[0]; o.v.shift"),
  tuple.("a place, or", "h = {}; h[1] ||= a[0]; h[1].shift"),
  tuple.("a lambda's default", "f = ->(b = a[0]) { b.shift }; f.()"),
  list.("a multiple write", "b, _ = a; b.unshift(\"s\")"),
  list.("a multiple write to a global", "$b, _ = a; $b.unshift(\"s\")"),
  list.("a for", "for b in a do b.unshift(\"s\") end"),
  list.("a for of a global", "for $b in a do $b.unshift(\"s\") end"),
  list.("a global", "$b = a[0]; $b.unshift(\"s\")"),
  list.("a global, or", "$b ||= a[0]; $b.unshift(\"s\")"),
  list.("a block's default", "[1].each { |x, b = a[0]| b.unshift(\"s\") }"),
  flat.("a global", "$b = a; $b.unshift(\"s\")"),
  flat.("a global, or", "$b ||= a; $b.unshift(\"s\")"),
  flat.("a lambda's keyword", "->(b: a) { b.unshift(\"s\") }.call"),
  above.("a bare super", "a", "1"),
  above.("a bare super, an optional parameter", "a = 1", ""),
  above.("a bare super, a keyword", "a: 1", "")
].freeze
