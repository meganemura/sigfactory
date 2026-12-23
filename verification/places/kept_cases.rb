# frozen_string_literal: true

# Ways to a tuple or a list that no read of its variable shows where it went:
# another name given before the variable had it, an element that is a tuple
# itself, a call that gives the receiver back, a super with no arguments, a
# method that hands an instance variable out. For bin/probe; Ruby says at
# each run that the value changed.
def self.q(body, more = "") = "class Q\n#{more.gsub(/^(?=.)/, "  ")}  def hold = yield\n  def run\n#{body.gsub(/^/, "    ")}\n  end\nend\n"
def self.kase(name, text, run = "Q.new.run", method = "Q#run") = [name, text, run, method]

BEFORE = {
  "tap before the write" => "a = 7.5.divmod(2).tap { |t| KEPT << t }\nKEPT.last.shift\na.first", "itself before the write" => "a = (KEPT << 7.5.divmod(2)).last\nKEPT.last.shift\na.first",
  "a method that keeps it" => "a = keep(7.5.divmod(2))\n@kept.shift\na.first", "a chain of writes" => "@row = a = 7.5.divmod(2)\n@row.shift\na.first", "a chain of locals" => "b = a = 7.5.divmod(2)\nb.shift\na.first",
  "a list of a constant" => "KEPT << 7.5.divmod(2)\na = KEPT.last\nKEPT.last.shift\na.first", "a list" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs.last.shift\na.first",
  "a list under each" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs.each(&:shift)\na.first", "a list by each and a block" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs.each { |x| x.shift }\na.first",
  "a list by a number" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs.each { _1.shift }\na.first", "a list by it" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs.each { it.shift }\na.first",
  "a list by for" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nfor x in xs do x.shift end\na.first", "a list by a multiple write" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nb, = xs\nb.shift\na.first",
  "a list by a splat" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nb, = *xs\nb.shift\na.first", "a list by a pattern" => "xs = [7.5].map { |x| x.divmod(2) }\na = xs.last\nxs => [b]\nb.shift\na.first",
  "a memo in a hash" => "rows = Hash.new { |all, k| all[k] = 7.5.divmod(k) }\na = rows[2]\nrows[2].shift\na.first", "a multiple write with a star" => "*b = 7.5.divmod(2)\nb.shift\nb.first",
  "a write in a call" => "KEPT << (a = 7.5.divmod(2))\nKEPT.last.shift\na.first", "a write in a list" => "xs = [a = 7.5.divmod(2)]\nxs.last.shift\na.first", "a write at a block's end" => "a = nil\nhold { a = 7.5.divmod(2) }.shift\na.first",
  "a write in a condition" => "a = nil\n(b = (a = 7.5.divmod(2))) && b.shift\na.first"
}.map { |name, body| kase("before: #{name}", "KEPT = []\n#{q(body, "def keep(x) = @kept = x\n")}") }

COPIES = {
  "dup" => "xs.dup", "map" => "xs.map { |x| x }", "map with to_a" => "xs.map { |x| x.itself }", "select" => "xs.select { true }", "sort_by" => "xs.sort_by { |x| x.size }", "reverse" => "xs.reverse", "plus" => "xs + []", "plus the other way" => "[] + xs",
  "first of a number" => "xs.first(1)", "a range" => "xs[0..]", "take" => "xs.take(1)", "values_at" => "xs.values_at(0)", "compact" => "xs.compact", "uniq" => "xs.uniq", "a splat" => "[*xs]", "to_a" => "xs.to_a", "sort" => "xs.sort", "flatten" => "xs.flatten(0)",
  "each_with_object" => "xs.each_with_object([]) { |x, all| all << x }", "inject" => "xs.inject([]) { |all, x| all + [x] }", "partition" => "xs.partition { true }.first", "group_by" => "xs.group_by { 1 }[1]", "each_slice" => "xs.each_slice(1).first", "rotate" => "xs.rotate", "union" => "xs | []",
  "a filter_map" => "xs.filter_map { |x| x }", "entries" => "xs.entries", "a slice" => "xs.slice(0, 1)", "a zip" => "xs.zip([1]).map(&:first)", "to_h" => "xs.to_h { |x| [1, x] }.values", "min_by" => "[xs.min_by(&:size)]", "find" => "[xs.find { true }]", "a chunk" => "xs.slice_when { false }.first",
  "a lazy one" => "xs.lazy.map { |x| x }.to_a", "an enumerator" => "xs.each.to_a", "each_entry" => "xs.each_entry.to_a", "product" => "xs.product([1]).map(&:first)", "a set" => "xs.to_set.to_a", "with_index" => "xs.each_with_index.map { |x, _| x }", "next" => "[xs.each.next]"
}.map { |name, copy| kase("a copy of a list: #{name}", q("xs = [7.5].map { |x| x.divmod(2) }\nys = #{copy}\nys.last.shift\nxs.last&.first")) }

INNER = {
  "a name for an element" => "b = a.first\nb.shift", "by an index" => "b = a[0]\nb.shift", "by at" => "b = a.at(0)\nb.shift", "by dig" => "b = a.dig(0)\nb.shift", "by fetch" => "b = a.fetch(0)\nb.shift", "a multiple write" => "b, _ = a\nb.shift", "a multiple write of both" => "b, c = a\nb.shift\nc",
  "a nested multiple write" => "(b, _), _ = [a]\nb.shift", "a pattern" => "a => [b, _]\nb.shift", "a for" => "for b in a do b.shift if b.is_a?(Array) end", "each" => "a.each { |b| b.shift if b.is_a?(Array) }", "each by a number" => "a.each { _1.shift if _1.is_a?(Array) }", "each by a symbol" => "a.first(1).each(&:shift)",
  "sent" => "a.first.public_send(:shift)", "sent under a name" => "b = a.first\nb.public_send(:shift)", "in a list" => "[a.first].first.shift", "handed on" => "low(a.first)", "handed on under a name" => "b = a.first\nlow(b)", "a block's end" => "hold { a.first }.shift", "a values_at" => "b, = a.values_at(0)\nb.shift",
  "a min_by" => "b = a.max_by(&:to_s)\nb.shift", "a find" => "b = a.find { |x| x.is_a?(Array) }\nb.shift", "a comparison" => "a.include?(Cut.new)", "a comparison by index" => "a.index(Cut.new)", "a count" => "a.count(Cut.new)", "a comparison of it" => "a.first == Cut.new", "a case" => "case a.first\nwhen ->(b) { b.shift } then 1\nend",
  "a splat" => "b, = *a\nb.shift", "a reverse" => "b = a.reverse.last\nb.shift", "a dup" => "b = a.dup\nb.first.shift", "a dup in one" => "a.dup.first.shift", "a then" => "a.first.then { |b| b.shift }", "a tap by a number" => "a.first.tap { _1.shift }"
}.map { |name, body| kase("a tuple in a tuple: #{name}", "class Cut\n  def to_ary = [1]\n  def ==(other) = (other.shift if other.is_a?(Array); false)\nend\n#{q("a = { k: 2.5 }.each_with_index.to_a.fetch(0)\n#{body}\na[0][0]", "def low(b) = b.shift\n")}") }

BACK = {
  "each of each" => "b = a.each.each { 1 }\nb.shift", "an enumerator under a name" => "e = a.each\ne.each { 1 }.shift", "both under a name" => "e = a.each\nb = e.each { 1 }\nb.shift", "both under a name, sent" => "e = a.each\nb = e.each { 1 }\nb.public_send(:shift)", "with_index" => "e = a.each\ne.with_index { 1 }.shift",
  "each_with_index" => "e = a.each_with_index\ne.each { 1 }.shift", "each_slice" => "e = a.each_slice(1)\ne.each { 1 }.shift", "each_cons" => "e = a.each_cons(1)\ne.each { 1 }.shift", "reverse_each" => "e = a.reverse_each\ne.each { 1 }.shift", "each_index" => "e = a.each_index\ne.each { 1 }.shift", "each_entry" => "e = a.each_entry\ne.each { 1 }.shift",
  "an enumerator handed on" => "low(a.each.each { 1 })", "an enumerator's end handed on" => "e = a.each\nlow(e.each { 1 })", "an enumerator handed on itself" => "e = a.each\nend_of(e)", "an enumerator in a block" => "e = a.each\nhold { e.each { 1 } }.shift", "an enumerator in a block itself" => "e = a.each\nhold { e }.each { 1 }.shift",
  "an enumerator in a list" => "[a.each].first.each { 1 }.shift", "presence" => "b = a.itself\nlow(b)", "a loop's result" => "e = a.each\n2.times { e.next }\nb = begin e.next rescue $!.result end\nb.shift", "to_enum" => "e = a.to_enum\ne.each { 1 }.shift", "each_with_object of it" => "[1].each.with_object(a).each { 1 }.shift",
  "a write of the read" => "b = a.each { 1 }\nb.shift", "a write of the read, in a condition" => "b = (a.each { 1 } if a)\nb.shift", "a multiple write's value" => "b = (x, y = a)\nb.shift\nx || y", "a for's value" => "b = (for x in a do 1 end)\nb.shift\nx", "an else" => "b = if rand > 2 then nil else a end\nb.shift",
  "a rescue" => "b = (raise rescue a)\nb.shift", "a rescue in a begin" => "b = begin\n  raise\nrescue StandardError\n  a\nend\nb.shift", "an ensure" => "b = begin\n  a\nensure\n  1\nend\nb.shift", "a case's branch" => "b = case 1\nwhen 1 then a\nend\nb.shift", "a pattern's branch" => "b = case 1\nin 1 then a\nend\nb.shift",
  "a block's binding" => "frame { 1 }.local_variable_get(:a).shift", "its own binding" => "binding.local_variable_get(:a).shift", "a string" => "eval(\"a.shift\")", "a guard" => "case 1\nin 1 if a.shift then 1\nelse 2\nend"
}.map { |name, body| kase("given back: #{name}", q("a = 7.5.divmod(2)\n#{body}\na.first", "def low(b) = b.shift\ndef end_of(e) = e.each { 1 }.shift\ndef frame(&work) = work.binding\n")) }

LISTS = {
  "a store at a block's end" => "hold { xs << \"c\" }.push(1)", "a sort! at a block's end" => "hold { xs.sort! }.push(1)", "a push" => "hold { xs.push(\"c\") }.push(1)", "a concat" => "hold { xs.concat([\"c\"]) }.push(1)", "a map!" => "hold { xs.map!(&:upcase) }.push(1)", "a tap" => "hold { xs.tap { 1 } }.push(1)", "a delete_if" => "hold { xs.delete_if { false } }.push(1)",
  "a break" => "b = hold { break xs << \"c\" }\nb.public_send(:push, 1)", "a case of a store" => "case xs << \"c\"\nwhen ->(b) { b.push(1) } then 1\nend", "a store's value" => "b = xs << \"c\"\nb.public_send(:push, 1)", "a store in a list" => "[xs << \"c\"].first.push(1)", "a store handed on" => "low(xs << \"c\")", "a store in a store" => "(xs << \"c\").public_send(:push, 1)",
  "a slice!" => "hold { xs.keep_if { true } }.push(1)", "an or" => "hold { xs || [] }.push(1)", "a write at a block's end" => "hold { b = xs }.push(1)", "each at a block's end" => "hold { xs.each { 1 } }.push(1)", "a lambda" => "read = -> { xs }\nread.call.push(1)", "a lambda with a store" => "read = -> { xs << \"c\" }\nread.call.push(1)",
  "an enumerator" => "e = xs.each\ne.each { 1 }.push(1)", "a fill" => "hold { xs.fill(\"c\") }.push(1)", "an unshift" => "hold { xs.unshift(\"c\") }.push(1)", "a shuffle!" => "hold { xs.shuffle! }.push(1)", "an insert" => "hold { xs.insert(0, \"c\") }.push(1)", "a reverse!" => "hold { xs.reverse! }.push(1)", "a compact!" => "hold { xs.tap(&:compact!) }.push(1)",
  "a guard" => "case 1\nin 1 if hold { xs }.push(1) then 1\nend", "a clear" => "hold { xs.clear }.push(1)", "a replace" => "hold { xs.replace([\"c\"]) }.push(1)", "an append" => "hold { xs.append(\"c\") }.push(1)", "a prepend" => "hold { xs.prepend(\"c\") }.push(1)", "a sort_by!" => "hold { xs.sort_by!(&:size) }.push(1)", "a uniq!" => "hold { xs.uniq! || xs }.push(1)"
}.map { |name, body| kase("a list: #{name}", q("xs = \"a b\".split\n#{body}\nxs.last", "def low(b) = b.push(1)\n")) }

HELD = {
  "attr_reader" => ["attr_reader :a\n", "Q.new.make.cut"], "a public def" => ["def a = @a\n", "Q.new.make.cut"], "a memo" => ["def a = @a ||= 1.divmod(2)\n", "Q.new.make.cut"], "a def with a return" => ["def a\n  return @a if @a\n  nil\nend\n", "Q.new.make.cut"], "a def with a condition" => ["def a = @a ? @a : nil\n", "Q.new.make.cut"], "a def with a rescue" => ["def a\n  @a\nrescue StandardError\n  nil\nend\n", "Q.new.make.cut"],
  "a def with each" => ["def a = @a.each { 1 }\n", "Q.new.make.cut"], "a private def" => ["private def a = @a\n", "Q.new.make.cut"], "a def under another name" => ["def a = @a\nalias b a\n", "Q.new.make.cut", "b"], "a def, sent" => ["private def a = @a\n", "Q.new.make.cut", "send(:a)"], "a method object" => ["private def a = @a\n", "Q.new.make.cut", "method(:a).call"],
  "by its name" => ["", "Q.new.make.cut", "instance_variable_get(:@a)"], "by a list of its names" => ["", "Q.new.make.cut", "instance_variable_get(instance_variables.first)"]
}.map { |name, (more, run, by)| kase("held: #{name}", "class Q\n  def make = (@a = 7.5.divmod(2); self)\n#{more.gsub(/^(?=.)/, "  ")}  def cut\n    #{by || "a"}.shift\n    read\n  end\n  def read = @a.first\nend\n", run, "Q#read") } +
  { "from outside" => "q.a.shift", "from outside, sent" => "q.public_send(:a).shift", "from outside, a pattern" => "q => { a: }\na.shift", "from outside, by to_proc" => "[q].map(&:a).first.shift" }.map { |name, body| kase("held: #{name}", "class Q\n  attr_reader :a\n  def deconstruct_keys(_) = { a: @a }\n  def make = (@a = 7.5.divmod(2); self)\n  def read = @a.first\nend\nclass Out\n  def go(q = Q.new.make)\n    #{body.gsub("\n", "\n    ")}\n    q.read\n  end\nend\n", "Out.new.go", "Q#read") }

ABOVE = [
  kase("a super with no arguments", "class P\n  def low(a) = a.shift\nend\nclass Q < P\n  def run = low(7.5.divmod(2))\n  private def low(a)\n    super\n    a.first\n  end\nend\n"), kase("a super with a block", "class P\n  def low(a) = a.shift\nend\nclass Q < P\n  def run = low(7.5.divmod(2))\n  private def low(a)\n    super { 1 }\n    a.first\n  end\nend\n"),
  kase("a super of a local written again", "class P\n  def low(a) = a.shift\nend\nclass Q < P\n  def run = low(1)\n  private def low(a)\n    a = 7.5.divmod(2)\n    super\n    a.first\n  end\nend\n"), kase("a parameter that the caller changes in a block", "class Q\n  def run\n    a = 7.5.divmod(2)\n    low(a) { a.shift }\n  end\n  private def low(b)\n    yield\n    b.first\n  end\nend\n"),
  kase("a parameter that the caller keeps", "class Q\n  def run = low(@kept = 7.5.divmod(2))\n  private def low(b)\n    @kept.shift\n    b.first\n  end\nend\n"), kase("a block parameter kept", "KEPT = []\nclass Q\n  def run\n    [7.5].map { |x| x.divmod(2) }.map { |b| KEPT << b; KEPT.last.shift; b.first }.first\n  end\nend\n"),
  kase("a block parameter by a number", "KEPT = []\nclass Q\n  def run\n    [7.5].map { |x| x.divmod(2) }.map { KEPT << _1; KEPT.last.shift; _1.first }.first\n  end\nend\n"), kase("a block parameter by it", "KEPT = []\nclass Q\n  def run\n    [7.5].map { |x| x.divmod(2) }.map { KEPT << it; KEPT.last.shift; it.first }.first\n  end\nend\n"),
  kase("a pair of a hash kept", "KEPT = []\nclass Q\n  def run\n    { k: 1 }.map { |pair| KEPT << pair; KEPT.last.shift; pair.first }.first\n  end\nend\n"), kase("a pair of a hash by a lambda", "class Q\n  def run\n    cut = ->(pair) { pair.shift; pair.first }\n    { k: 1 }.each_entry.map(&cut).first\n  end\nend\n")
]

CONTROLS = {
  "a tuple read" => "a = 7.5.divmod(2)\na.first", "a planted mistake" => "a = 7.5.divmod(2)\nb = a\nb.first", "a list read" => "xs = \"a b\".split\nxs.last", "a list stored" => "xs = \"a b\".split\nxs << \"c\"\nxs.last", "a list of tuples" => "xs = [7.5].map { |x| x.divmod(2) }\nxs.last&.first", "a tuple in a tuple" => "a = { k: 2.5 }.each_with_index.to_a.fetch(0)\na[0][0]"
}.map { |name, body| kase("control: #{name}", q(body)) }

CASES = (BEFORE + COPIES + INNER + BACK + LISTS + HELD + ABOVE + CONTROLS).freeze
