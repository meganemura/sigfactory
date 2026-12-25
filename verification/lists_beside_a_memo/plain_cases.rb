# frozen_string_literal: true

# `x = @l; x ||= "s"`: the checker says that x is a String, and it holds the list. Each form puts a String into the list by a way that
# the checker does not see for that reason, so `go` gives a String. The forms of `bin/probe`. "control" has no such way.
rows = []
memo = lambda do |id, title, body, more = "", run = "q.bad"|
  name = "Memo#{id.capitalize}"
  text = "#{"class #{name}Hold\n  class << self\n    attr_accessor :kept\n  end\n  attr_accessor :v\n  def initialize(v = nil) = @v = v\nend\n" if (body + more + run).include?("HOLD")}" \
         "class #{name}\n  def initialize = @l = [1]\n  def go = @l.last\n  def bad(w = 1)\n    x = @l\n    x ||= +\"s\"\n#{body.gsub(/^(?=.)/, "    ")}\n    1\n  end\n#{more.gsub(/^(?=.)/, "  ")}\nend\n"
  rows << ["#{id} #{title}", text.gsub("HOLD", "#{name}Hold"), "q = #{name}.new; #{run.gsub("HOLD", "#{name}Hold")}; q.go", "#{name}#go"]
end
memo.("a0", "control", "y = +\"u\"\ny << \"t\"")
# The branch on x fills the list by its own name, with no write in it.
memo.("a1", "a push if", "@l << \"t\" if x.is_a?(Array)")
memo.("a2", "a push unless", "@l << \"t\" unless x.is_a?(String)")
memo.("a3", "a push by or", "x.is_a?(String) or @l << \"t\"")
memo.("a4", "a push by and", "x.is_a?(Array) and @l.push(\"t\")")
memo.("a5", "a push in else", "case x\nwhen String then 1\nelse @l << \"t\"\nend")
memo.("a6", "a push in a pattern", "case x\nin String then 1\nin [*] then @l << \"t\"\nend")
memo.("a7", "a push in while", "while x.is_a?(Array) do @l << \"t\"; break end")
memo.("a8", "a push in until", "until x.is_a?(String) do @l << \"t\"; x = \"u\" end")
memo.("a9", "a push by a ternary", "x.is_a?(String) ? 1 : (@l << \"t\")")
memo.("a10", "a push in a method called there", "fill if x.is_a?(Array)", "def fill = @l << \"t\"")
memo.("a11", "a push after a kept answer", "b = x.is_a?(Array)\n@l << \"t\" if b")
memo.("a12", "a push after a kept answer twice", "b = x.is_a?(Array)\nc = !b\n@l << \"t\" unless c")
memo.("a13", "a push of the answer of a method", "@l << \"t\" if list?(x)", "def list?(v) = v.is_a?(Array)")
memo.("a14", "a push by ===", "@l << \"t\" if Array === x")
memo.("a15", "a push by respond_to?", "@l << \"t\" if x.respond_to?(:each)")
memo.("a16", "a push in a block of a branch", "if x.is_a?(Array)\n  [1].each { @l << \"t\" }\nend")
# A branch on x that the checker takes for one that always leaves, by a method of the class.
memo.("b1", "a method that raises", "stop if x.is_a?(String)\n@l << \"t\"", "def stop = raise(\"a\")")
memo.("b2", "a method that raises, in two steps", "stop if x.is_a?(String)\n@l << \"t\"", "def stop = halt\ndef halt = raise(\"a\")")
memo.("b3", "a method that raises, unless", "stop unless x.is_a?(Array)\n@l << \"t\"", "def stop = raise(\"a\")")
memo.("b4", "a method that raises, or", "x.is_a?(Array) || stop\n@l << \"t\"", "def stop = raise(\"a\")")
memo.("b5", "a loop with no end", "loop { 1 } if x.is_a?(String)\n@l << \"t\"")
memo.("b6", "a sleep for ever", "Process.exit(1) if x.is_a?(String)\n@l << \"t\"")
memo.("b7", "a method that raises, in case", "case x\nwhen String then stop\nend\n@l << \"t\"", "def stop = raise(\"a\")")
memo.("b8", "a method that raises in a block", "[1].each { stop if x.is_a?(String); @l << \"t\" }", "def stop = raise(\"a\")")
memo.("b9", "a method that raises with x", "stop(x) if x.is_a?(String)\n@l << \"t\"", "def stop(_v) = raise(\"a\")")
memo.("b10", "a class method that raises", "HOLD.stop if x.is_a?(String)\n@l << \"t\"", "", "HOLD.define_singleton_method(:stop) { raise(\"a\") }; q.bad")
memo.("b11", "a pattern that must match", "x => Array\n@l << \"t\"")
memo.("b12", "an abort by Kernel", "Kernel.abort if x.is_a?(String)\n@l << \"t\"")
memo.("b13", "a while with no end", "while x.is_a?(String) do 1 end\n@l << \"t\"")
memo.("b14", "an until with no end", "until x.is_a?(Array) do 1 end\n@l << \"t\"")
# An instance variable, a class, or a result carries x out of the def.
memo.("c1", "a variable read by another def", "@m = x", "def late = @m << \"t\"", "q.bad; q.late")
memo.("c2", "the same by a reader", "@m = x", "attr_reader :m\ndef late = m << \"t\"", "q.bad; q.late")
memo.("c3", "the same by a writer", "self.m = x", "attr_accessor :m\ndef late = m << \"t\"", "q.bad; q.late")
memo.("c4", "a list in a variable", "@m = [x]", "def late = @m.first << \"t\"", "q.bad; q.late")
memo.("c5", "a hash in a variable", "@m = { a: x }", "def late = @m[:a] << \"t\"", "q.bad; q.late")
memo.("c6", "a variable written in a branch", "@m = @l if x.is_a?(Array)", "def late = @m && @m << \"t\"", "q.bad; q.late")
memo.("c7", "a class", "HOLD.kept = x", "def late = HOLD.kept << \"t\"", "q.bad; q.late")
memo.("c8", "an object in a variable", "@m = HOLD.new(x)", "def late = @m.v << \"t\"", "q.bad; q.late")
memo.("c9", "a filled object in a variable", "(@m = HOLD.new).v = x", "def late = @m.v << \"t\"", "q.bad; q.late")
memo.("c10", "a class variable", "@@m = x", "def late = @@m << \"t\"", "q.bad; q.late")
memo.("c11", "a constant's list", "ROWS << x", "ROWS = []\ndef late = ROWS.last << \"t\"", "q.bad; q.late")
memo.("c12", "a lambda in a variable", "@m = -> { x }", "def late = @m.call << \"t\"", "q.bad; q.late")
memo.("c13", "a result", "return x", "def late = bad << \"t\"", "q.late")
memo.("c14", "a result by a condition", "return x if w == 1", "def late = bad << \"t\"", "q.late")
memo.("c15", "a yield", "yield x", "def late = bad { |v| v << \"t\" }", "q.late")
memo.("c16", "a yield two steps", "each_one { |v| w = v; yield w }\nyield x", "def each_one = nil\ndef late = bad { |v| v << \"t\" }", "q.late")
memo.("c17", "a variable, an or write", "@m ||= x", "def late = @m << \"t\"", "q.bad; q.late")
memo.("c18", "a variable by a multiple write", "@m, @n = x, 1", "def late = @m << \"t\"", "q.bad; q.late")
memo.("c19", "a variable by a rescue", "begin\n  raise \"a\"\nrescue => @e\n  @m = x\nend", "def late = @m << \"t\"", "q.bad; q.late")
memo.("c20", "an index write of a variable", "@m = {}\n@m[:a] = x", "def late = @m[:a] << \"t\"", "q.bad; q.late")
memo.("c21", "a fiber", "f = Fiber.new { x }\n(f.resume) << \"t\"")
memo.("c22", "an enumerator", "e = Enumerator.new { |y| y << x }\ne.next << \"t\"")
memo.("c23", "a string", "ObjectSpace._id2ref(\"\#{x.object_id}\".to_i) << \"t\" rescue @l << \"t\"")
# A list from a call, and a def with no parameters.
memo.("d1", "a call that gives an object with the list", "z = nil\nz ||= HOLD.new(@l)\nz.v << \"t\"")
memo.("d2", "a call that gives an object of any class", "z = nil\nz ||= pick\nz << \"t\"", "def pick = [@l, 1].first")
memo.("d3", "a call by a reader", "z = nil\nz ||= l\nz << \"t\"", "attr_reader :l")
memo.("d4", "a call by itself", "z = nil\nz ||= @l.itself\nz << \"t\"")
memo.("d5", "a safe call", "z = nil\nz ||= @l&.itself\nz << \"t\"")
memo.("d6", "a call with a block pass", "z = nil\nz ||= @l.then(&:itself)\nz << \"t\"")
memo.("d7", "a call of a method with a memo", "z = nil\nz ||= pick\nz << \"t\"", "def pick\n  e = @l\n  e ||= +\"s\"\n  e\nend")
memo.("d8", "a def with no parameters and a block", "z = pick { @l }\nz << \"t\"", "def pick\n  e = yield\n  e ||= +\"s\"\n  e\nend")
memo.("d9", "a def with no parameters by a splat", "z = pick(*[])\nz << \"t\"", "def pick\n  e = @l\n  e ||= +\"s\"\n  e\nend")
memo.("d10", "a call whose method keeps the argument", "z = nil\nz ||= keep(@l)\nlate", "def keep(v) = (@m = v; +\"s\")\ndef late = @m << \"t\"")
# Controls of each group: the same way, and the String goes into something else.
memo.("a0b", "control of a branch", "y = +\"u\"\ny << \"t\" if x.is_a?(Array)")
memo.("a0c", "control of a branch with a call", "fill if x.is_a?(Array)", "def fill = +\"u\" << \"t\"")
memo.("b0", "control of a method that raises", "stop if x.is_a?(String)\ny = +\"u\"\ny << \"t\"", "def stop = raise(\"a\")")
memo.("c0", "control of a variable", "@m = x", "def late = @m.to_s", "q.bad; q.late")
memo.("c0b", "control of a result", "return w", "def late = bad", "q.late")
memo.("d0", "control of a call", "z = nil\nz ||= pick\nz << \"t\"", "def pick = +\"u\"")
memo.("d0b", "control of an object", "z = nil\nz ||= HOLD.new(+\"u\")\nz.v << \"t\"")
CASES = rows.freeze
