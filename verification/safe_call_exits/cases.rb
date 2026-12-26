# frozen_string_literal: true

# Cases for bin/probe: exits after a safe call, `next` with several values, and picks from a list of expansions. README.md has the result.
nilx = "x = [1].find { false }"
get = ->(body, extra = "") { "class Q; #{extra}; def get\n#{body}\nend; end" }
guards = {
  "stop method" => ["x&.to_s and stop!\nx", "def stop! = raise('x')"],
  "stop private" => ["x&.to_s and stop!\nx", "private def stop! = raise('x')"],
  "stop self" => ["x&.to_s and self.stop!\nx", "def stop! = raise('x')"],
  "if both leave" => ["x&.to_s and (true ? (return 0) : (return 1))\nx"],
  "if else both" => ["x&.to_s and (if @a then return 0 else return 1 end)\nx"],
  "case leaves" => ["x&.to_s and (case @a when 1 then return 0 else return 1 end)\nx"],
  "loop leaves" => ["x&.to_s and loop { return 0 }\nx"],
  "write or" => ["(x&.to_s or nil) and return 0\nx"],
  "write ||" => ["(x&.to_s || false) and return 0\nx"],
  "or write" => ["y = nil\ny ||= x&.to_s and return 0\nx"],
  "ivar or write" => ["(@y ||= x&.to_s) and return 0\nx"],
  "if modifier" => ["(x&.to_s if true) and return 0\nx"],
  "begin" => ["begin; x&.to_s; end and return 0\nx"],
  "bang bang" => ["!!x&.to_s and return 0\nx"],
  "equal" => ["x&.to_s == '1' and return 0\nx"],
  "global write" => ["$y_q = x&.to_s and return 0\nx"],
  "through a local" => ["y = x\ny&.to_s and return 0\nx"],
  "through a local back" => ["y = x\nx&.to_s and return 0\ny"],
  "write in receiver" => ["(y = x)&.to_s and return 0\ny"],
  "write in receiver x" => ["(y = x)&.to_s and return 0\nx"],
  "argument" => ["1.then { x&.to_s } and return 0\nx"],
  "op argument" => ["true & x&.to_s and return 0\nx"],
  "unless or" => ["(!x&.to_s) or return 0\nx"],
  "not or" => ["not x&.to_s or return 0\nx"],
  "unless and" => ["unless x&.to_s and @a.nil?\n@b = 1\nelse\nreturn 0\nend\nx"],
  "if and" => ["return 0 if x&.to_s and @a.nil?\nx"],
  "if then" => ["if x&.to_s and @a.nil?\nreturn 0\nend\nx"],
  "ternary" => ["(x&.to_s and @a.nil?) ? (return 0) : 1\nx"],
  "double bang or" => ["!(!(x&.to_s)) and return 0\nx"],
  "nand nand" => ["!(!(x&.to_s and @a.nil?)) and return 0\nx"],
  "or in not" => ["!(x&.to_s || false) or return 0\nx"],
  "chain" => ["x&.succ&.succ and return 0\nx"],
  "try" => ["x&.nil?.nil? and return 0\nx"],
  "interp" => ["x&.to_s and return 0\n\"\#{x.inspect}\"\nx"],
  "pin" => ["x&.to_s and return 0\ncase nil\nin ^x then 1\nend\nx"],
  "hash short" => ["x&.to_s and return 0\n{ x: }[:x]"],
  "comment slice" => ["(x # one\n)&.to_s and return 0\nx"],
  "space slice" => ["( x )&.to_s and return 0\nx"],
  "op write" => ["x&.to_s and return 0\nx ||= nil"],
  "and write" => ["x&.to_s and return 0\nx &&= 2"],
  "write value" => ["x&.to_s and return 0\ny = x"],
  "splat" => ["x&.to_s and return 0\n[*x, x].last"],
  "ensure" => ["begin\nx&.to_s and return 0\nensure\n@z = x\nend\n@z"],
  "rescue" => ["begin\nx&.to_s and raise('a')\nrescue\n1\nend\nx"],
  "binding" => ["x&.to_s and return 0\nbinding.local_variable_get(:x)"],
  "retry loop" => ["r = nil\n2.times { |i| r = x; x&.to_s and next }\nr"],
  "while" => ["r = nil\ni = 0\nwhile (i += 1) < 3\nr = x\nx&.to_s and break\nend\nr"],
  "until modifier" => ["i = 0\nbegin\ni += 1\nx&.to_s and break\nend until i > 1\nx"]
}
rows = guards.map { |name, (body, extra)| ["g #{name}", get.("#{nilx}\n#{body}", extra || ""), "Q.new.get"] }
ivars = { "reader" => "top&.to_s and return 0\ntop", "self reader" => "self.top&.to_s and return 0\ntop", "parens reader" => "top()&.to_s and return 0\ntop", "ivar reader" => "@top&.to_s and return 0\ntop", "reader ivar" => "top&.to_s and return 0\n@top" }
rows += ivars.map { |name, body| ["i #{name}", "class Q; attr_reader :top; def fill = @top = 1; def get\n#{body}\nend; end", "Q.new.get"] }
rows += [["g control", get.("x = [1].find { true }\nreturn 0 if x.nil?\nx"), "Q.new.get"], ["g kept", get.("#{nilx}\ny = 2\nx&.to_s and return 0\ny"), "Q.new.get"]]
packs = { "splat only" => "next *[1]", "bare" => "next", "bare paren" => "next()", "one" => "next 's'", "break two" => "break 1, 2", "break splat" => "break *[1]", "break one" => "break 's'", "in begin" => "begin; next 1, 2; end", "in while" => "while true; break; end; next 1, 2", "control" => "next 5" }
rows += packs.flat_map do |name, line|
  %w[select tap one_more].map do |on|
    ["p #{on} #{name}", { "probe.rb" => "class Q; def #{on} = yield; def get = #{on} { \n#{line} unless false\n1 }; end", "sig/q.rbs" => "class Q\n  def #{on}: [A] () { () -> A } -> A\nend\n" }, "Q.new.get"]
  end
end
rows += [["p filter_map", { "probe.rb" => "class Q; def filter_map = yield; def get = filter_map { next unless false; 1 }; end", "sig/q.rbs" => "class Q\n  def filter_map: [A] () { () -> A } -> A\nend\n" }, "Q.new.get"],
         ["p filter_map two", "class Q; def get = [1].filter_map { |x| next x, 's' if x; 1 }; end", "Q.new.get"],
         ["p real select", "class Q; def get = [1].select { |x| next 1, 2 if x; true }; end", "Q.new.get"],
         ["p lambda", "class Q; def get = -> { return 1, 2 if true; 1 }.call; end", "Q.new.get"],
         ["p def", "class Q; def get\nreturn 1, 2 if @a.nil?\n1\nend; end", "Q.new.get"]]
picks = ["[*@l, **{}].first", "[**@o,].first", "[{ **@o }].first", "[**@o].to_a.first", "[[**@o]].first.first", "[*[**@o]].first", "[**{}].min_by { 1 }", "[**@o].first(1).first", "[1, **@o].first",
         "Set[**@o].first", "Array[**@o].first", "Array.[](**@o).first", "[**@o].minmax.first", "[**@o].sum", "[**@o].reduce { |a, _| a }", "[**@o].max_by { 1 }", "[**@o].find { true }", "[**@o].at(0)", "[**@o][0]", "[**@o].last&.size", "[*nil].first", "[**nil].first", "[**@o].sort.first", "%w[].first", "[*@l, *@l].sample", "[**@o].shuffle.sample", "[**@o] .first", "[ **@o ].first", "[\"a\": 1].first", "[**(@o)].last"]
rows += picks.map { |pick| ["k #{pick}", "class Q; def initialize; @o = {}; @l = [1].take(0); end; def get = #{pick}; end", "Q.new.get"] }
tests = { "sample first" => "list = [**@o]\nreturn 0 if list.empty?\nlist.first", "word" => "list = [**@o]\nlist.first" }
rows += tests.map { |name, body| ["k #{name}", "class Q; def initialize = @o = {}; def get\n#{body}\nend; end", "Q.new.get"] }
CASES = rows.map { |name, source, value| [name.tr("\n", " "), source, value] }
