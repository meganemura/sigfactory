# frozen_string_literal: true

# A def whose result does not read a local that the checker follows wrong,
# and whose result is wrong all the same: what the exits of such a def may
# still take from the local.
#
#   bin/probe --checker scarp verification/locals_again/exits.rb
ITEM = <<~RUBY
  class Item
    def tell = 1
    def stop = raise("no")
    def list = "1 2".split.map(&:to_i)
    def each_one
      yield 1
      :done
    end
  end
  class Other
    def tell = "a"
    def stop = 5
    def list = "a".split
    def each_one = "x"
  end
RUBY
row = lambda do |name, body, expression = "Q.new.get"|
  text = "#{ITEM}\nclass Q\n  def one = Item.new\n  def other = Other.new\n  def word = \"a\".dup\n  def held(value) = (@held = value)\n#{body.gsub(/^(?=.)/, "  ")}\nend\n"
  [name, { "probe.rb" => text }, expression, *(expression.match?(/\.ask\z/) ? ["Q#ask"] : [])]
end
# x is held: the checker keeps the type of its first write past the block.
stale = ->(first, then_write, rest) { "def get\n  x = #{first}\n  [1].each { x = #{then_write} }\n#{rest.gsub(/^(?=.)/, "  ")}\nend\n" }
number = ->(rest) { stale.("1", "\"a\"", rest) }
nothing = ->(rest) { stale.("nil", "\"a\"", rest) }
word = ->(rest) { stale.("\"a\"", "nil", rest) }
thing = ->(rest) { stale.("Item.new", "Other.new", rest) }

CASES = [
  # Controls: the result has nothing of x, and has a type.
  row.("control: x is only printed", number.("x.to_s\n5")),
  row.("control: x goes to a method", number.("held(x)\n:done")),
  row.("control: x is the result", number.("x")),
  # A collection that the def made before, and that took x.
  row.("into a list, <<", number.("list = [0]\nlist << x\nlist")),
  row.("into a list, push", number.("list = [0]\nlist.push(x)\nlist")),
  row.("into a list, []=", number.("list = [0]\nlist[0] = x\nlist")),
  row.("into a list, []= read", number.("list = [0]\nlist[0] = x\nlist.first")),
  row.("into a list, concat", number.("list = [0]\nlist.concat([x])\nlist")),
  row.("into a list, insert", number.("list = [0]\nlist.insert(0, x)\nlist.first")),
  row.("into a list, map!", number.("list = [0]\nlist.map! { x }\nlist")),
  row.("into a list, fill", number.("list = [0]\nlist.fill(x)\nlist")),
  row.("into a list, replace", number.("list = [0]\nlist.replace([x])\nlist")),
  row.("into a list in a block", number.("list = [0]\n[1].each { list << x }\nlist")),
  row.("into a hash, []=", number.("table = { a: 0 }\ntable[:a] = x\ntable")),
  row.("into a hash, []= read", number.("table = { a: 0 }\ntable[:a] = x\ntable[:a]")),
  row.("into a hash, store", number.("table = { a: 0 }\ntable.store(:a, x)\ntable")),
  row.("into a hash, merge!", number.("table = { a: 0 }\ntable.merge!(a: x)\ntable")),
  row.("into a hash, default=", number.("table = { a: 0 }\ntable.default = x\ntable[:b]")),
  row.("into a hash, op write", number.("table = { a: nil }\ntable[:a] ||= x\ntable[:a]")),
  row.("into a list of another name", number.("list = [0]\nsame = list\nsame << x\nlist")),
  row.("into a list inside a list", number.("list = [[0]]\nlist.first << x\nlist")),
  row.("into a set", number.("list = Set[0]\nlist.add(x)\nlist.to_a")),
  row.("into a list by each_with_object", number.("[1].each_with_object([0]) { |_, list| list << x }")),
  row.("into a list by reduce", number.("[1].reduce([0]) { |list, _| list << x }")),
  row.("into a list by tap", number.("[0].tap { |list| list << x }")),
  row.("into a text", number.("text = +\"b\"\ntext << x.to_s\ntext")),
  # A variable of the object.
  row.("into a variable of the object", number.("@kept = 0\n@kept = x\n@kept")),
  row.("into a variable, op write", number.("@kept = nil\n@kept ||= x\n@kept")),
  row.("into a struct", number.("box = Struct.new(:a).new(0)\nbox.a = x\nbox.a")),
  # A call on x that never returns, as the checker reads it.
  row.("a call the checker takes for bot", thing.("return \"early\" if 1.zero?\nx.stop\n5")),
  row.("a call that is bot in a branch", thing.("return :late if x.stop\n5")),
  row.("a call that is bot and the rest", thing.("y = 1\nx.stop\n\"the rest\"")),
  row.("a call that is bot in an argument", thing.("held(x.stop)\n\"the rest\"")),
  row.("a call that is bot, then a return", thing.("x.stop\nreturn \"a\"")),
  row.("a call that is bot in a rescue", thing.("begin\n  x.stop\n  \"rest\"\nrescue RuntimeError\n  1\nend")),
  row.("a call that is bot in a case arm", thing.("case one.tell\nwhen 1\n  x.stop\n  \"arm\"\nelse 2\nend")),
  # A test of something made from x, not of x.
  row.("a test of a call on a local that took x", number.("y = [x]\nreturn 5 if y.first.is_a?(Integer)\n\"rest\"")),
  row.("a test of a copy", number.("y = x\nreturn 5 if y.is_a?(Integer)\n\"rest\"")),
  row.("a case of a copy", number.("y = x\ncase y\nwhen Integer then 5\nelse \"rest\"\nend")),
  row.("a test of a copy, nil", nothing.("y = x\nreturn \"there\" if y\n5")),
  row.("a test of a copy, never nil", word.("y = x\nreturn 5 unless y\n\"there\"")),
  row.("a safe call on a copy", nothing.("y = x\ny&.then { return \"a\" }\n5")),
  row.("a test of a block's parameter", number.("[x].each { |y| return \"a\" unless y.is_a?(Integer) }\n5")),
  row.("a test of a block's parameter, nil", nothing.("[x].each { |y| return \"a\" if y }\n5")),
  row.("a pattern on a copy", number.("y = x\ncase y\nin Integer then 5\nin String then \"rest\"\nend")),
  row.("a pattern on x", number.("case x\nin Integer then 5\nin String then \"rest\"\nend")),
  row.("a pattern of one line", number.("return 5 if x in Integer\n\"rest\"")),
  row.("a pattern on a list of x", number.("case [x]\nin [Integer] then 5\nin [String] then \"rest\"\nend")),
  row.("a case with no subject", number.("case\nwhen x.is_a?(Integer) then 5\nelse \"rest\"\nend")),
  row.("an or with a return", nothing.("x or return 5\n\"there\"")),
  row.("an or with a return, a word", word.("x or return 5\n\"there\"")),
  row.("an or write with a return", word.("x ||= (1.zero? ? 6 : (return 5))\n\"there\"")),
  row.("an or write with a return, nil", nothing.("x ||= (1.zero? ? 6 : (return 5))\n\"there\"")),
  row.("an and write with a return", nothing.("x &&= (1.zero? ? 6 : (return \"a\"))\n5")),
  row.("an or write of a copy", word.("y = x\ny ||= (1.zero? ? 6 : (return 5))\n\"there\"")),
  row.("an unless with raise", word.("raise ArgumentError unless one\n(x || (return 5))\n\"there\"")),
  row.("a loop until x", nothing.("until x\n  x = \"b\"\n  return 5\nend\n\"there\"")),
  row.("a while on a copy", nothing.("y = x\nwhile y\n  return \"in\"\nend\n5")),
  row.("a ternary in an argument", nothing.("held(x ? (return \"a\") : 1)\n5")),
  row.("a test in text", nothing.("held(\"\#{(return \"a\") if x}\")\n5")),
  row.("a not", nothing.("return 5 if !x\n\"there\"")),
  row.("a nil?", nothing.("return 5 if x.nil?\n\"there\"")),
  row.("a test by a method", nothing.("return 5 if x == nil\n\"there\"")),
  row.("a class test the other way", number.("return 5 if Integer === x\n\"rest\"")),
  row.("a loop with break", nothing.("loop { break if x; return 5 }\n\"there\"")),
  row.("a flag from x", nothing.("there = !x.nil?\nreturn \"a\" if there\n5")),
  row.("a flag from a test of x", number.("there = x.is_a?(Integer)\nreturn 5 if there\n\"rest\"")),
  row.("a value by a copy, nil", nothing.("y = x\ny ? \"there\" : 5")),
  row.("a value by a copy, never nil", word.("y = x\ny ? \"there\" : 5")),
  row.("an if by a copy, nil", nothing.("y = x\nif y\n  \"there\"\nelse\n  5\nend")),
  row.("an unless by a copy", word.("y = x\nunless y\n  5\nelse\n  \"there\"\nend")),
  row.("an if by the class of a copy", number.("y = x\nif y.is_a?(Integer)\n  5\nelse\n  \"rest\"\nend")),
  row.("another local by a copy, nil", nothing.("y = x\nz = 5\nz = \"there\" if y\nz")),
  row.("another local by a copy, never nil", word.("y = x\nz = \"there\"\nz = 5 unless y\nz")),
  row.("another local by a flag", number.("there = x.is_a?(Integer)\nz = 5\nz = \"rest\" unless there\nz")),
  row.("an if by a flag", nothing.("there = x.nil?\nif there\n  5\nelse\n  \"rest\"\nend")),
  row.("a case by a flag", nothing.("there = x.nil?\ncase there\nwhen true then 5\nelse \"rest\"\nend")),
  row.("a case by what a method says of x", nothing.("there = x.class\ncase there.name\nwhen \"NilClass\" then 5\nelse \"rest\"\nend")),
  row.("a case by a block's parameter", number.("z = 5\n[x].each do |y|\n  case y\n  when Integer then return 5\n  else return \"rest\"\n  end\nend\nz")),
  row.("an and by a copy", nothing.("y = x\ny && (return \"there\")\n5")),
  row.("an or by a copy", word.("y = x\ny || (return 5)\n\"there\"")),
  row.("a case of a copy with an if in it", number.("y = x\nz = case y when Integer then 5 else \"rest\" end\nz")),
  row.("a pin", number.("case \"a\"\nin ^x then \"rest\"\nin String then 5\nend")),
  row.("a when of x", number.("case \"a\"\nwhen x then \"rest\"\nelse 5\nend")),
  row.("a when of a copy", number.("y = x\ncase \"a\"\nwhen y then \"rest\"\nelse 5\nend")),
  row.("a when of a class in a copy", stale.("Integer", "String", "y = x\ncase \"a\"\nwhen y then \"rest\"\nelse 5\nend")),
  # The parameter of a block, and what else takes an element.
  row.("a block's parameter", number.("[x].each { |e| return e }\n5")),
  row.("a block's _1", number.("[x].each { return _1 }\n5")),
  row.("a block's it", number.("[x].each { return it }\n5")),
  row.("a block's _2", number.("[[0, x]].each { return _2 if _1 }\n5")),
  row.("a for's index", number.("for e in [x] do return e end\n5")),
  row.("a for's index, after it", number.("for e in [x] do end\ne")),
  row.("a for's second index", number.("for a, e in [[0, x]] do return e end\n5")),
  row.("a block's deep parameter", number.("[[0, [x]]].each { |a, (e)| return e }\n5")),
  row.("a block's rest", number.("[x].each { |*e| return e }\n5")),
  row.("a block's last after a rest", number.("[[0, x]].each { |*a, e| return e }\n5")),
  row.("a block's parameter with a default", number.("[x].each { |e = 5| return e }\n5")),
  row.("a block's keyword", number.("[{ e: x }].each { |h| h.then { |e:, **| return e } }\n5")),
  row.("a block's rest of keywords", number.("[{ e: x }].each { |h| h.then { |**e| return e } }\n5")),
  row.("a hash's value", number.("{ a: x }.each { |k, e| return e }\n5")),
  row.("tap", number.("x.tap { return _1 }\n5")),
  row.("then, it", number.("x.then { return it }\n5")),
  row.("a lambda handed on", number.("[x].each(&->(e) { @e = e })\n@e")),
  row.("a pattern of a local that took x", number.("y = [x]\ny => [e]\ne")),
  row.("a case with in of a local that took x", number.("y = [x]\ncase y\nin [e] then e\nend")),
  row.("a rescue's variable", stale.("ArgumentError.new", "KeyError.new", "begin\n  raise x\nrescue StandardError => e\n  e\nend")),
  # Collections that are no literal of the def.
  row.("into a list of a call", number.("list = one.list\nlist << x\nlist")),
  row.("into a list of new", number.("list = Array.new(2, 0)\nlist[0] = x\nlist")),
  row.("into a hash of new", number.("table = Hash.new(0)\ntable[:a] = x\ntable")),
  row.("into a hash of a call", number.("table = one.list.to_h { [_1, 1] }\ntable[1] = x\ntable[1]")),
  row.("into a set, <<", number.("list = Set[0]\nlist << x\nlist.first")),
  row.("into a set of a call", number.("list = one.list.to_set\nlist << x\nlist.first(9)")),
  row.("into a set in a block", number.("list = Set[0]\n[1].each { list << x }\nlist.max_by(&:to_s)")),
  row.("into a set of a set", number.("list = Set[Set[0]]\nlist.first << x\nlist.first.to_a")),
  row.("into a set by merge", number.("list = Set[0]\nlist.merge([x])\nlist.to_a")),
  row.("into a set by a method", number.("list = Set[0]\nfill(list, x)\nlist.to_a\nend\ndef fill(list, one)\n  list << one")),
  row.("into a set of the object", number.("@set = Set[0]\n@set << x\n@set.to_a")),
  row.("into a set of the object, another method", number.("@set = Set[0]\n@set << x\n5\nend\ndef kept = @set.to_a\ndef ask = (get; kept)\ndef last = 1\ndef more\n1"), "Q.new.ask"),
  row.("into a list a method keeps", number.("kept << x\n5\nend\ndef kept = @kept ||= one.list\ndef ask = (get; kept)\ndef more\n1"), "Q.new.ask"),
  # x is another name of a collection that the exit reads.
  row.("x is a name of a set", stale.("Set[\"a\"]", "y", "x << \"b\"\ny.to_a").sub("def get\n", "def get\n  y = Set[0]\n")),
  row.("x is a name of a list", stale.("other.list", "y", "x << \"b\"\ny").sub("def get\n", "def get\n  y = one.list\n")),
  row.("a copy of x is a name of a list", stale.("other.list", "y", "z = x\nz << \"b\"\ny").sub("def get\n", "def get\n  y = one.list\n")),
  row.("x is an element of a list", stale.("other.list", "y.first", "x << \"b\"\ny").sub("def get\n", "def get\n  y = [0].map { one.list }\n")),
  row.("x is handed to a method that adds", stale.("other.list", "y", "add(x)\ny").sub("def get\n", "def add(list) = list << \"b\"\ndef get\n  y = one.list\n")),
  row.("into a weak map", number.("list = ObjectSpace::WeakMap.new\nlist[:a] = x\nlist[:a]")),
  row.("into an enumerator", number.("Enumerator.new { |to| to << 0; to << x }.to_a")),
  row.("into a method's own list", number.("one.list.push(x)")),
  row.("into a list, tap", number.("one.list.tap { |list| list << x }")),
  # Reads with no read node.
  row.("ends with an or write", number.("x ||= 5")),
  row.("ends with an op write", stale.("1", "1.5", "x += 1")),
  row.("ends with an and write", number.("x &&= x")),
  row.("another local takes an or write", number.("y = (x ||= 5)\ny")),
  row.("a return of an or write", number.("return x ||= 5")),
  row.("ends with a for over x", stale.("one.list", "other.list", "for e in x do end")),
  row.("ends with a for over x, one var", stale.("one.list", "other.list", "for _ in x do held(1) end")),
  row.("ends with a while", number.("while x\n  break\nend")),
  row.("ends with a hash of x", number.("{ x: }")),
  row.("ends with a splat of x", stale.("one.list", "other.list", "[*x]")),
  row.("a return in a block of super", "def then = super\ndef get\n  x = 1\n  [1].each { x = \"a\" }\n  x.then { |y| return y }\nend\n"),
  # A block that the call on x runs, or does not.
  row.("a return in the block of a call on x", thing.("x.each_one { return \"a\" }\n5")),
  row.("a return in the block, x runs none", stale.("Other.new", "Item.new", "x.each_one { return \"a\" }\n5")),
  row.("a return in the block of each", stale.("5", "other.list", "x.each { return \"a\" }\n5")),
  row.("a return in the block of nil", stale.("nil", "other.list", "x.each { return \"a\" }\n5")),
  row.("a return in the block of an empty list", stale.("one.list.first(0)", "other.list", "x.each { |e| return e }\n5")),
  row.("a return of a block's parameter", stale.("one.list", "other.list", "x.each { |e| return e }\n5")),
  row.("a return of _1", stale.("one.list", "other.list", "x.each { return _1 }\n5")),
  row.("a return of it", stale.("one.list", "other.list", "x.each { return it }\n5")),
  row.("a return of a second parameter", stale.("{ a: 1 }", "{ a: \"a\" }", "x.each { |k, v| return v }\n5")),
  row.("a return of a rest parameter", stale.("[[1]]", "[[\"a\"]]", "x.each { |*v| return v }\n5")),
  row.("a return of a deep parameter", stale.("[[1, [2]]]", "[[1, [\"a\"]]]", "x.each { |a, (b)| return b }\n5")),
  row.("a return in a for", stale.("one.list", "other.list", "for e in x do return e end\n5")),
  row.("a local from a for", stale.("one.list", "other.list", "y = 0\nfor e in x do y = e end\ny")),
  row.("a local from a for, itself", stale.("one.list", "other.list", "for e in x do end\ne")),
  row.("a break with x", number.("[1].each { break x }")),
  row.("a next with x", number.("[1].map { next x }")),
  row.("a break with x from a loop", number.("loop { break x }")),
  row.("a while with a break", number.("while true do break x end")),
  row.("a throw with x", number.("catch(:out) { throw :out, x }")),
  row.("a block parameter through a chain", stale.("one.list", "other.list", "x.map { |e| e }.each { |f| return f }\n5")),
  row.("a block parameter two calls on", stale.("one.list", "other.list", "kept = x.each_slice(1)\nkept.each { |f| return f }\n5")),
  row.("a pattern takes from x", stale.("one.list", "other.list", "x => [e]\ne")),
  row.("a pattern takes by a hash", stale.("{ a: 1 }", "{ a: \"a\" }", "x => { a: }\na")),
  row.("a case takes from x", stale.("one.list", "other.list", "case x\nin [e] then e\nend")),
  row.("a named capture of x", stale.("\"\"", "\"a\"", "/(?<e>a)/ =~ x\ne")),
  row.("a match of x", stale.("\"\"", "\"a\"", "x =~ /(a)/\n$1")),
  row.("a rescue takes from x", stale.("ArgumentError", "KeyError", "begin\n  raise x\nrescue IndexError => e\n  e\nrescue ArgumentError\n  5\nend")),
  row.("a rescue of class x", stale.("ArgumentError", "KeyError", "begin\n  raise KeyError\nrescue x => e\n  e\nend")),
  # A def, a proc, or a lambda that carries x.
  row.("a lambda that gives x", number.("give = -> { x }\ngive.call")),
  row.("a lambda that takes x", number.("give = ->(y) { y }\ngive.call(x)")),
  row.("a proc that gives x", number.("give = proc { x }\ngive.call")),
  row.("a lambda that writes", number.("z = 0\ngive = -> { z = x }\ngive.call\nz")),
  row.("a lambda that returns", number.("give = -> { return x }\ngive.call")),
  row.("a block that writes another local", number.("z = 0\n[1].each { z = x }\nz")),
  row.("a yield of x", "def get\n  x = 1\n  [1].each { x = \"a\" }\n  yield x\nend\ndef ask = get { |y| y }\n", "Q.new.ask"),
  row.("a yield of x, its value", "def get\n  x = 1\n  [1].each { x = \"a\" }\n  yield x\nend\n", "Q.new.get { |y| y }"),
  row.("a define_singleton_method", number.("define_singleton_method(:give) { x }\ngive")),
  row.("a method of a class made here", number.("Class.new { define_method(:give) { x } }.new.give")),
  row.("a call of the def itself", "def get(n = 0)\n  x = 1\n  [1].each { x = \"a\" }\n  return 5 if n == 1\n  held(x)\n  @held\nend\n"),
  row.("super with x", "def initialize_copy(o) = o\ndef get\n  x = 1\n  [1].each { x = \"a\" }\n  Array.new(1, x)\nend\n"),
  # Overloads: x chooses the overload of a call whose value is read later.
  row.("x chooses an overload", number.("y = [\"b\"].first(1)\nz = [1, 2, 3].sum(x.is_a?(String) ? 0.0 : 0)\nz")),
  row.("x as an index", stale.("0", "(0..1)", "y = [1, 2][x]\ny")),
  row.("x as an index, at the end", stale.("0", "(0..1)", "[1, 2][x]")),
  # Loops that write twice.
  row.("a held local in a while", "def get\n  x = nil\n  y = 0\n  2.times { x = \"a\" }\n  while y < 2\n    y += 1\n    return \"in\" if x\n  end\n  5\nend\n"),
  row.("a retry", "def get\n  x = nil\n  begin\n    raise \"no\" if x.nil?\n    \"there\"\n  rescue RuntimeError\n    x = 1\n    retry\n  end\nend\n"),
  row.("an ensure", "def get\n  x = nil\n  begin\n    5\n  ensure\n    x = \"a\"\n    return x\n  end\nend\n"),
  row.("a value of an ensure", "def get\n  x = 1\n  [1].each { x = \"a\" }\n  begin\n    5\n  ensure\n    held(x)\n  end\nend\n"),
  # A global, a constant, a class variable.
  row.("a global", number.("$kept_g = 0\n$kept_g = x\n$kept_g")),
  row.("a class variable", number.("@@kept = 0\n@@kept = x\n@@kept")),
  row.("a thread", number.("Thread.new { x }.value")),
  row.("a thread's own", number.("y = 0\nThread.new { y = x }.join\ny")),
  row.("defined?", number.("defined?(x) ? 5 : \"no\""))
].freeze
