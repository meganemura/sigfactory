# frozen_string_literal: true

# A local that `||=` writes may hold a list from before, and the checker says
# it holds the value written. Every other name that takes it, by any way, is
# one more name of the list; a name that never meets it is not.
GOES = {
  "right: no other name" => "y = +\"u\"\ny << \"t\"",
  "written" => "y = x\ny << \"t\"", "written twice" => "z = x\ny = z\ny << \"t\"", "in a list" => "z = [x]\ny = z.first\ny << \"t\"", "in a hash" => "z = { a: x }\ny = z[:a]\ny << \"t\"",
  "in a list filled" => "z = [+\"s\"]\nz[0] = x\ny = z[0]\ny << \"t\"", "in a list pushed" => "z = [+\"s\"]\nz.push(x)\ny = z.last\ny << \"t\"", "in a list concat" => "z = [+\"s\"]\nz.concat([x])\ny = z.last\ny << \"t\"",
  "in a part of a list" => "w = [[+\"s\"]]\nz = w.first\nz << x\ny = w.first.last\ny << \"t\"", "in a list by a multiple write" => "z = [+\"s\"]\nz[0], _w = x, 1\ny = z[0]\ny << \"t\"", "in an object by a multiple write" => "z = Hold.new(+\"s\")\nz.v, _w = x, 1\ny = z.v\ny << \"t\"",
  "in a list by a for" => "z = [+\"s\"]\nfor z[0] in [x] do end\ny = z[0]\ny << \"t\"", "by a number, kept" => "y = +\"s\"\n[x].each { y = _1 }\ny << \"t\"",
  "in an object" => "z = Hold.new(x)\ny = z.v\ny << \"t\"", "in an object filled" => "z = Hold.new(+\"s\")\nz.v = x\ny = z.v\ny << \"t\"", "in an object of an object" => "z = Hold.new(+\"s\")\nw = [z]\nz.v = x\ny = w.first.v\ny << \"t\"",
  "in an object by a call" => "z = Hold.new(+\"s\")\nput(z, x)\ny = z.v\ny << \"t\"", "in an object by a keyword" => "z = Hold.new(+\"s\")\nlay(on: z, v: x)\ny = z.v\ny << \"t\"", "in a class" => "Hold.kept = x\ny = Hold.kept\ny << \"t\"",
  "in a block" => "[1].each { y = x; y << \"t\" }", "by a block's own" => "[x].each { |y| y << \"t\" }", "by it" => "[x].each { it << \"t\" }", "by a number" => "[x].each { _1 << \"t\" }", "by a pair" => "{ a: x }.each { |_, y| y << \"t\" }",
  "by then" => "x.then { |y| y << \"t\" }", "by a lambda" => "f = -> { x }\ny = f.call\ny << \"t\"", "by a lambda with a default" => "f = ->(y = x) { y << \"t\" }\nf.call", "by a proc handed" => "y = take { x }\ny << \"t\"",
  "by a yield" => "y = give(x) { |v| v }\ny << \"t\"", "by a yield that fills" => "z = [+\"s\"]\ngive(x) { |v| z << v }\ny = z.last\ny << \"t\"",
  "in a multiple write" => "y, _z = x, 1\ny << \"t\"", "in a nested write" => "(y, _w), _z = [x, 1], 2\ny << \"t\"", "in a pattern" => "case { a: x }\nin { a: y } then y << \"t\"\nend", "by =>" => "{ a: x } => { a: y }\ny << \"t\"", "by in" => "{ a: x } in { a: y }\ny << \"t\"",
  "in a for" => "for y in [x] do y << \"t\" end", "by a ternary" => "y = 1.zero? ? +\"s\" : x\ny << \"t\"", "by an or" => "y = nil || x\ny << \"t\"", "by an if" => "y = +\"s\"\ny = x if 1.positive?\ny << \"t\"", "by a case" => "y = case 1 when 1 then x else +\"s\" end\ny << \"t\"",
  "by a rescue" => "y = begin\n  Integer(\"a\")\n  +\"s\"\nrescue ArgumentError\n  x\nend\ny << \"t\"", "by an ensure" => "y = +\"s\"\nbegin\n  1\nensure\n  y = x\nend\ny << \"t\"", "in a loop" => "y = +\"s\"\n2.times do\n  y << \"t\"\n  y = x\nend",
  "by a loop's end" => "y = loop { break x }\ny << \"t\"", "by a catch" => "y = catch(:a) { throw :a, x }\ny << \"t\"", "by another memo" => "y = nil\ny ||= x\ny << \"t\"", "by an and" => "y = 1\ny &&= x\ny << \"t\"",
  "by a class asked" => "y = +\"s\"\ny = @l if x.is_a?(Array)\ny << \"t\"", "by a class asked, unless" => "y = +\"s\"\ny = @l unless x.is_a?(String)\ny << \"t\"", "by a class asked, and" => "y = +\"s\"\nx.is_a?(Array) && (y = @l)\ny << \"t\"",
  "by a class asked, case" => "y = +\"s\"\ncase x\nwhen Array then y = @l\nend\ny << \"t\"", "by a class asked, while" => "y = +\"s\"\nwhile x.is_a?(Array)\n  y = @l\n  break\nend\ny << \"t\"", "by a class asked, ternary" => "y = x.is_a?(Array) ? @l : +\"s\"\ny << \"t\"",
  "by a class asked and kept" => "b = x.is_a?(Array)\ny = +\"s\"\ny = @l if b\ny << \"t\"", "by a class asked, leaves" => "y = @l\ny = +\"s\" and return 1 if x.is_a?(String)\ny << \"t\"", "by a class asked, stops" => "y = +\"s\"\nz = 1\nx.is_a?(Array) or raise\ny = @l\ny << \"t\"",
  "by a text run" => "y = +\"s\"\neval(\"y = x\")\ny << \"t\"", "by a binding" => "y = +\"s\"\nbinding.local_variable_set(:y, x)\ny << \"t\"", "by a send" => "y = [\"itself\"].map { |n| x.public_send(n) }.first\ny << \"t\"",
  "by an argument" => "add(x)", "by a keyword" => "addk(v: x)", "by a splat" => "addall(*[x])", "by an argument twice" => "over(x)", "by a write in an argument" => "same(y = x)\ny << \"t\"", "by a word in a list" => "y, = *x.then { [_1] }\ny << \"t\"",
  "by a global" => "$memo_names = x\ny = $memo_names\ny << \"t\"", "by an instance variable" => "@m = x\n@m << \"t\"", "by a method that ends so" => "ends << \"t\"", "by a result" => "back(x) << \"t\"", "by a tap" => "x.tap { |y| y << \"t\" }",
  "by an operator" => "x += [2]\nx = @l\nx << \"t\"", "by a default" => "deflt << \"t\"", "beside one line" => "y = +\"s\"; z = x; y << \"t\"; z << \"t\""
}.freeze
MORE = {
  "add(" => "def add(v) = v << \"t\"", "addk(" => "def addk(v:) = v << \"t\"", "addall(" => "def addall(*v) = v.each { _1 << \"t\" }", "over(" => "def over(v) = plus(v)\ndef plus(v) = v << \"t\"",
  "put(" => "def put(z, v) = z.v = v", "lay(" => "def lay(on:, v:) = on.v = v", "take " => "def take = yield", "give(" => "def give(v) = yield(v)", "same(" => "def same(v) = v", "back(" => "def back(v) = v",
  "ends" => "def ends\n  e = @l\n  e ||= +\"s\"\n  e\nend", "deflt" => "def deflt(e = @l)\n  e ||= +\"s\"\n  e\nend"
}.freeze
HOLD = "class Hold\n  class << self\n    attr_accessor :kept\n  end\n  attr_accessor :v\n  def initialize(v) = @v = v\nend\n"
CASES = GOES.each_with_index.map do |(name, body), i|
  k = "Mn#{i}"
  ["#{name}", "#{HOLD.gsub("Hold", "#{k}Hold") if body.include?("Hold")}class #{k}\n  def initialize = @l = [1]\n  def go = @l.last\n  def bad\n    x = @l\n    x ||= +\"s\"\n#{body.gsub("Hold", "#{k}Hold").gsub(/^/, "    ")}\n    1\n  end\n#{MORE.filter_map { |word, code| "#{code.gsub(/^/, "  ")}\n" if body.include?(word) }.join}end\n", "q = #{k}.new; (q.bad rescue nil); q.go", "#{k}#go"]
end.push(
  ["right: a name that never meets it", "class MnR\n  def initialize = @l = [1]\n  def go = @l.last\n  def fine\n    x = nil\n    x ||= +\"s\"\n    y = +\"u\"\n    y << \"t\"\n    x\n  end\nend\n", "q = MnR.new; q.fine; q.go", "MnR#go"],
  ["right: the memo itself", "class MnS\n  def initialize = @l = [1]\n  def go = @l.last\n  def find(w) = w.empty? ? nil : w.dup\n  def fine\n    x = find(\"\")\n    x ||= find(\"s\")\n    x\n  end\nend\n", "q = MnS.new; q.fine; q.go", "MnS#go"]
).freeze
