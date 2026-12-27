# frozen_string_literal: true

# Several defs that start on one line, and types of block and trailing
# parameters. Each form breaks its line in Ruby but the ones named "control".
J = "require \"json\"\n"
c = ->(body, more = "") { "#{J}#{more}class Desk\n#{body.gsub(/^/, "  ")}\nend\n" }
two = "class Desk\n  def read: () -> String\n  def tail: () -> String\nend\n"
READ = "the result of Desk#read"
TAIL = "the result of Desk#tail"
r = ->(name) { "!Desk.new.#{name}.is_a?(String)" }
blk = ->(type) { "class Desk\n  def run: () { #{type} -> void } -> void\nend\n" }
got = ->(at, klass, how = "*a") { "g = nil; Desk.new.run { |#{how}| g = a }; !g[#{at}].is_a?(#{klass})" }
FORMS = [
  ["bad first", c["def read; JSON.parse('1'); end; def tail; 'a'; end"], two, READ, r["read"]],
  ["bad second", c["def read; 'a'; end; def tail; JSON.parse('1'); end"], two, TAIL, r["tail"]],
  ["both bad", c["def read; JSON.parse('1'); end; def tail; JSON.parse('2'); end"], two, READ, r["read"]],
  ["both bad, second", c["def read; JSON.parse('1'); end; def tail; JSON.parse('2'); end"], two, TAIL, r["tail"]],
  ["return hidden first", c["def tail = 'a'; def read; return JSON.parse('1') if @a.nil?\n x = JSON.parse('\"s\"')\n raise unless String === x\n x\nend"], two, READ, r["read"]],
  ["return hidden second", c["def read; return JSON.parse('1') if @a.nil?\n x = JSON.parse('\"s\"')\n raise unless String === x\n x\nend; def tail = 'a'"], two, READ, r["read"]],
  ["is_a? first", c["def read; x = JSON.parse('1'); def x.is_a?(_) = true; raise unless x.is_a?(String); x; end; def tail; 'a'; end".sub("JSON.parse('1')", "JSON.parse('[1]')")], two, READ, "!(String === Desk.new.read)"],
  ["is_a? second", c["def read; 'a'; end; def tail; x = JSON.parse('[1]'); def x.is_a?(_) = true; raise unless x.is_a?(String); x; end"], two, TAIL, "!(String === Desk.new.tail)"],
  ["same name twice", c["def read; 'a'; end; def read; JSON.parse('1'); end"], two, READ, r["read"]],
  ["class side beside", c["def self.read; 'a'; end; def read; JSON.parse('1'); end"], two, READ, r["read"]],
  ["class side bad", c["def self.read; JSON.parse('1'); end; def read; 'a'; end"], "class Desk\n  def self.read: () -> String\n  def read: () -> String\nend\n", "the result of Desk.read", "!Desk.read.is_a?(String)"],
  ["two classes", "#{J}class Desk; def read; 'a'; end; end; class Lid; def read; JSON.parse('1'); end; end\n", "class Desk\n  def read: () -> String\nend\nclass Lid\n  def read: () -> String\nend\n", "the result of Lid#read", "!Lid.new.read.is_a?(String)"],
  ["def in a def", c["def read; def tail; JSON.parse('1'); end; 'a'; end"], two, TAIL, "Desk.new.read; #{r["tail"]}"],
  ["yields on a line", c["def run; yield 1; end; def tail; yield 2; end"], "class Desk\n  def run: () { (String) -> void } -> void\n  def tail: () { (String) -> void } -> void\nend\n", "what Desk#run hands its block", got[0, "String"]],
  ["yields on a line, second", c["def run; yield 1; end; def tail; yield 2; end"], "class Desk\n  def run: () { (String) -> void } -> void\n  def tail: () { (String) -> void } -> void\nend\n", "what Desk#tail hands its block", got[0, "String"].sub("run", "tail")],
  ["yield in a one line def of a class on the side", c["def self.run; yield 'a'; end; def run; yield 1; end"], "class Desk\n  def self.run: () { (String) -> void } -> void\n  def run: () { (String) -> void } -> void\nend\n", "what Desk#run hands its block", got[0, "String"]],
  ["block second", c["def run; yield 'a', 2; end"], blk["(String, String)"], "block parameter 2 of Desk#run", got[1, "String"]],
  ["block optional", c["def run; yield 'a', 2; end"], blk["(String, ?String)"], "block parameter 2 of Desk#run", got[1, "String"]],
  ["block rest", c["def run; yield 'a', 2; end"], blk["(String, *String)"], "what Desk#run hands its block through *", got[1, "String"]],
  ["block after a rest", c["def run; yield 'a', 1, 2; end"], blk["(String, *Integer, String)"], "block parameter 1 from the end for Desk#run", got[2, "String"]],
  ["block two after a rest", c["def run; yield 1, 2, 'a'; end"], blk["(*Integer, String, String last)"], "block parameter 2 from the end for Desk#run", got[1, "String"]],
  ["block keyword", c["def run; yield 'a', k: 1; end"], blk["(String, k: String)"], "keyword k that Desk#run hands its block", got["1", "NilClass", "*a, k:"].sub("g = a", "g = [0, k]")],
  ["block keyword rest", c["def run; yield 'a', k: 1; end"], blk["(String, **String)"], "what Desk#run hands its block through **", "g = nil; Desk.new.run { |a, **o| g = o }; !g[:k].is_a?(String)"],
  ["block by call", c["def run(&b) = b.call('a', 2)"], blk["(String, String)"], "block parameter 2 of Desk#run", got[1, "String"]],
  ["trailing", c["def put(*r, last) = last.size\ndef go = put(1, JSON.parse('1.5'))"], "class Desk\n  def put: (*Integer r, String last) -> untyped\n  def go: () -> untyped\nend\n", "last of Desk#put", "begin; Desk.new.go; false; rescue NoMethodError; true; end"],
  ["trailing with no name", c["def put(*r, last) = last.size\ndef go = put(1, JSON.parse('1.5'))"], "class Desk\n  def put: (*Integer, String) -> untyped\n  def go: () -> untyped\nend\n", "parameter 1 from the end of Desk#put", "begin; Desk.new.go; false; rescue NoMethodError; true; end"],
  ["keyword rest", c["def put(**o) = o.fetch(:a)\ndef go = put(a: JSON.parse('1.5'))"], "class Desk\n  def put: (**String o) -> untyped\n  def go: () -> untyped\nend\n", "**o of Desk#put", "!Desk.new.go.is_a?(String)"],
  ["rest", c["def put(*o) = o.fetch(0)\ndef go = put(JSON.parse('1.5'))"], "class Desk\n  def put: (*String o) -> untyped\n  def go: () -> untyped\nend\n", "*o of Desk#put", "!Desk.new.go.is_a?(String)"],
  ["control", c["def read; 'a'; end; def tail; 'b'; end"], two, READ, r["read"]],
]
