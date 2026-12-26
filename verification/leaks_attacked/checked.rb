# frozen_string_literal: true

# Lines that a check in the code seems to close, and that Ruby still breaks. Beside them, forms named "control" that hold, where a
# row is one too many.
J = "JSON.parse(t)"
d = ->(body, more = "") { "require \"json\"\n#{more}class Desk\n#{body.gsub(/^/, "  ")}\nend\n" }
kept = "kept = #{J}\nraise TypeError unless String === kept\nkept"
defl = ->(body) { "def l(t)\n  #{body.gsub("\n", "\n  ")}\nend" }
L = "the result of Desk#l"
STR = "class Desk\n  def l: (String t) -> String\nend\n"
one = "!Desk.new.l('1').is_a?(String)"
res = ->(name, body, more = "", rbs = STR, wrong = one) { [name, d[defl[body], more], rbs, L, wrong] }
TAKE = "class Desk\n  def go: (String t) -> untyped\n  def take: (String kept) -> untyped\n  def x: () -> untyped\nend\n"
T = "kept of Desk#take"
arg = lambda do |name, go, more = "", wrong = "k = Desk.new; (k.go('1') rescue 0); k.x.any? { !_1.is_a?(String) }", rbs = TAKE, take = "def take(kept) = x << kept"|
  [name, d["def x = @x ||= []\ndef go(t)\n  #{go.gsub("\n", "\n  ")}\nend\nprivate\n#{take}", more], rbs, T, wrong]
end
G = "kept = #{J}\nraise TypeError unless String === kept\n"
CASE = "class Desk\n  def l: (String t) -> singleton(Desk)\nend\n"
pick = "case t\nwhen 'a' then Desk\nelse raise ArgumentError\nend"
PICK = "Desk.new.l('a').to_s != 'Desk'"
FORMS = [
  res["=== of the class replaced", kept, "def String.===(other) = true\n"],
  res["=== of Module replaced", kept, "class Module\n  def ===(other) = true\nend\n"],
  res["=== of Class replaced", kept, "class Class\n  def ===(other) = true\nend\n"],
  res["=== extended", kept, "module Loose\n  def ===(other) = true\nend\nString.extend(Loose)\n"],
  res["=== by define", kept, "String.define_singleton_method(:===) { |_| true }\n"],
  ["raise replaced in the class", d["def raise(*) = nil\n#{defl[kept]}"], STR, L, one],
  ["raise replaced in a module", d["include Quiet\n#{defl[kept]}", "module Quiet\n  def raise(*) = nil\nend\n"], STR, L, one],
  ["raise replaced in a subclass", d[defl[kept]] + "class Low < Desk\n  def raise(*) = nil\nend\n", STR, L, "!Low.new.l('1').is_a?(String)"],
  ["raise replaced on one object", d[defl[kept]] + "ODD = Desk.new\nODD.define_singleton_method(:raise) { |*| nil }\n", STR, L, "!ODD.l('1').is_a?(String)"],
  res["raise replaced in Object", kept, "class Object\n  def raise(*) = nil\nend\n"],
  res["written after the check", "kept = 'a'\nraise TypeError unless String === kept\nkept = #{J}\nkept"],
  res["written in the raise line", "kept = 'a'\nraise TypeError unless String === kept && (kept = #{J})\nkept"],
  res["check of another local", "kept = #{J}\nother = 'a'\nraise TypeError unless String === other\nkept"],
  res["check under a condition", "kept = #{J}\nif t == '2'\n  raise TypeError unless String === kept\nend\nkept"],
  res["check with or", "kept = #{J}\nraise TypeError unless String === kept || t == '1'\nkept"],
  res["check of a wider class", "kept = #{J}\nraise TypeError unless Object === kept\nkept"],
  res["check of a class with the name", kept.sub("String", "Desk::String"), "", STR, one].then { |n, r, s, l, w| [n, r.sub("class Desk\n", "class Desk\n  String = Integer\n"), s, l, w] },
  res["return before the check", "kept = #{J}\nreturn kept if t == '1'\nraise TypeError unless String === kept\nkept"],
  res["return in a block", "[1].each { return #{J} }\n#{kept}"],
  res["rescue that gives", "begin\n  #{kept.gsub("\n", "\n  ")}\nrescue TypeError\n  #{J}\nend"],
  ["ensure that returns", d["def l(t)\n  #{kept.gsub("\n", "\n  ")}\nensure\n  return #{J}\nend"], STR, L, one],
  res["if with no question mark", "kept = #{J}\nkept if String === kept"],
  res["if with an else", "kept = #{J}\nif String === kept\n  kept\nelse\n  #{J}\nend", "", STR.sub("-> String", "-> String?")],
  res["if on the other side", "kept = #{J}\nkept unless String === kept", "", STR.sub("-> String", "-> String?")],
  res["list of checked", "kept = JSON.parse('[1]')\nraise TypeError unless Array === kept\nkept", "", STR.sub("-> String", "-> Array[String]"), "Desk.new.l('1').first.is_a?(Integer)"],
  res["filled after the check", "kept = JSON.parse('[\"a\"]')\nraise TypeError unless Array === kept\nkept << 1\nkept", "", STR.sub("-> String", "-> Array[String]"), "Desk.new.l('1').last.is_a?(Integer)"],
  # classes a case gives
  res["class constant given again", pick, "class Desk; end\nHeld = Desk\n", CASE, PICK].then { |n, r, s, l, w| [n, r + "class Low; end\nObject.send(:remove_const, :Desk)\nDesk = Low\n", s, l, "Held.new.l('a').to_s != 'Desk' && Held.new.l('a') != Held"] },
  res["class constant in the class", pick, "", CASE, PICK].then { |n, r, s, l, w| [n, r.sub("class Desk\n", "class Desk\n  Desk = Integer\n"), s, l, w] },
  res["class constant by const_set", pick, "", CASE, PICK].then { |n, r, s, l, w| [n, r + "Desk.const_set(:Desk, 5)\n", s, l, w] },
  res["class constant from a module", pick, "module Names\n  Desk = 5\nend\n", CASE, PICK].then { |n, r, s, l, w| [n, r.sub("class Desk\n", "class Desk\n  include Names\n"), s, l, w] },
  res["class constant computed", pick, "module Names\n  const_set(\"De\" + \"sk\", 5)\nend\n", CASE, PICK].then { |n, r, s, l, w| [n, r.sub("class Desk\n", "class Desk\n  include Names\n"), s, l, w] },
  res["class case, else returns", pick.sub("raise ArgumentError", "nil"), "", CASE, "!Desk.new.l('b').is_a?(Class)"],
  res["class case, no else", pick.sub("else raise ArgumentError\n", ""), "", CASE, "!Desk.new.l('b').is_a?(Class)"],
  res["class case, own raise", pick, "", CASE, "!Desk.new.l('b').is_a?(Class)"].then { |n, r, s, l, w| [n, r.sub("class Desk\n", "class Desk\n  def raise(*) = nil\n"), s, l, w] },
  res["class case, return first", "return 5 if t == 'c'\n#{pick}", "", CASE, "!Desk.new.l('c').is_a?(Class)"],
  res["class case, two", "case t\nwhen 'a' then Desk\nwhen 'b' then Integer\nelse raise ArgumentError\nend", "", CASE, "Desk.new.l('b') != Desk"],
  # writers
  ["writer that changes the value", d["def raw=(t)\n  @raw = t\n  JSON.parse('1')\nend"], "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "Desk.new.send(:raw=, 'a').is_a?(Integer)"],
  ["writer replaced below", d["attr_writer :raw"] + "class Low < Desk\n  def raw=(t)\n    super\n    JSON.parse('1')\n  end\nend\n", "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "Low.new.send(:raw=, 'a').is_a?(Integer)"],
  ["writer prepended", d["attr_writer :raw"] + "Desk.prepend(Module.new { define_method(:raw=) { |_t| JSON.parse('1') } })\n", "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "Desk.new.send(:raw=, 'a').is_a?(Integer)"],
  ["writer def replaced below", d["def raw=(t)\n  @raw = t\nend"] + "class Low < Desk\n  def raw=(t)\n    super\n    JSON.parse('1')\n  end\nend\n", "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "Low.new.send(:raw=, 'a').is_a?(Integer)"],
  ["writer def replaced below, plain", d["def raw=(t)\n  @raw = t\nend"] + "class Low < Desk\n  def raw=(t) = 5\nend\n".sub("(t) = 5", "(t)\n    5\n  end"), "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "Low.new.send(:raw=, 'a').is_a?(Integer)"],
  ["writer on one object", d["attr_writer :raw"] + "ODD = Desk.new\nODD.define_singleton_method(:raw=) { |_t| 5 }\n", "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "ODD.send(:raw=, 'a').is_a?(Integer)"],
  ["method replaced below", d["def raw(t) = t"] + "class Low < Desk\n  def raw(t) = JSON.parse('1')\nend\n", "class Desk\n  def raw: (String t) -> String\nend\n", "the result of Desk#raw", "Low.new.raw('a').is_a?(Integer)"],
  ["writer handed another", d["attr_writer :raw\ndef go(t) = self.raw = #{J}"], "class Desk\n  def raw=: (String t) -> String\n  def go: (String t) -> untyped\nend\n", "t of Desk#raw=", "Desk.new.go('1').is_a?(Integer)"],
  # arguments
  arg["second caller", "#{G}take(kept)", "", "k = Desk.new; k.two('1'); k.x.any?(Integer)", TAKE.sub("def x", "def two: (String t) -> untyped\n  def x")].then { |n, r, *o| [n, r.sub("class Desk\n", "class Desk\n  def two(t) = take(#{J})\n"), *o] },
  arg["second caller after", "#{G}take(kept)", "", "k = Desk.new; k.two('1'); k.x.any?(Integer)", TAKE.sub("def x", "def two: (String t) -> untyped\n  def x")].then { |n, r, *o| [n, r.sub(/end\n\z/, "  public def two(t) = take(#{J})\nend\n"), *o] },
  arg["second caller by send", "#{G}take(kept)\nsend(:take, 1)", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)"],
  arg["second caller by a splat", "#{G}take(kept)\ntake(*[1])", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)"],
  arg["second caller by a method object", "#{G}take(kept)\n[1].each(&method(:take))", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)"],
  arg["second caller in a class with no type", "#{G}take(kept)", "", "k = Desk.new; Pen.new(k).go; k.x.any?(Integer)"].then { |n, r, *o| [n, r + "class Pen\n  def initialize(k) = @k = k\n  def go = @k.send(:take, 1)\nend\n", *o] },
  arg["same line", "#{G}take(kept); take(#{J}.to_i)", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)"],
  arg["default", "#{G}take(kept)\ntake", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)", TAKE.sub("(String kept)", "(?String kept)"), "def take(kept = JSON.parse('1')) = x << kept"],
  arg["guard elsewhere", "kept = #{J}\nif t == '2'\n  raise TypeError unless String === kept\nend\ntake(kept)"],
  arg["written between", "kept = 'a'\nraise TypeError unless String === kept\ntake(kept = #{J})"],
  arg["written in the receiver", "kept = 'a'\nraise TypeError unless String === kept\n(kept = #{J}; self).send(:itself).instance_eval { take(kept) }"],
  arg["two in a row", "kept = 'a'\nraise TypeError unless String === kept\nkept = #{J}\ntake(kept)"],
  arg["guard with ===  replaced", "#{G}take(kept)", "def String.===(other) = true\n"],
  arg["guard with raise replaced", "#{G}take(kept)"].then { |n, r, *o| [n, r.sub("class Desk\n", "class Desk\n  def raise(*) = nil\n"), *o] },
  arg["guard of a wider class", "kept = #{J}\nraise TypeError unless Object === kept\ntake(kept)"],
  arg["guard with nil", "kept = #{J}\nraise TypeError unless String === kept || NilClass === kept\ntake(kept)", "", "k = Desk.new; k.go('null'); k.x.any?(NilClass)"],
  arg["guard with an integer", "kept = #{J}\nraise TypeError unless String === kept || Integer === kept\ntake(kept)"],
  arg["guard with and", "kept = #{J}\nraise TypeError unless String === kept && t || t == '1'\ntake(kept)"],
  arg["keyword behind a call", "#{G}take(b: (kept = #{J}), kept: kept)", "", "k = Desk.new; k.go('1') rescue 0; k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)", TAKE.sub("(String kept)", "(b: untyped, kept: String)"), "def take(b:, kept:) = x << kept"].then { |n, r, *o| [n, r.sub("(kept = #{J})", "(kept = 1)"), *o] },
  arg["keyword replaced by a splat", "#{G}take(kept: kept, **{ kept: 1 })", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)", TAKE.sub("(String kept)", "(kept: String)"), "def take(kept:) = x << kept"],
  arg["parameter written in the def", "#{G}take(kept)", "", "k = Desk.new; k.go('\"a\"'); k.x.any?(Integer)", TAKE.sub("def x: () -> untyped", "def x: () -> untyped\n  def l: (String) -> String").sub("(String kept)", "(String kept)"), "def take(kept)\n  kept = JSON.parse('1')\n  x << kept\nend"].then { |n, r, s, _, w| [n + " (no claim on the caller)", r, s, T, "false && #{w}"] },
  # more ways to replace a writer or a test
  *{
    "a class made below" => ["LOW = Class.new(Desk) { def raw=(t) = (super; 1) }\n".sub("(t) = (super; 1)", "(t); super(t); JSON.parse('1'); end"), "LOW.new"],
    "a module in a class below" => ["module Odd\n  def raw=(t)\n    JSON.parse('1')\n  end\nend\nclass Low < Desk\n  include Odd\nend\n", "Low.new"],
    "a named module prepended" => ["module Odd\n  def raw=(t)\n    JSON.parse('1')\n  end\nend\nDesk.prepend(Odd)\n", "Desk.new"],
    "a module on one object" => ["module Odd\n  def raw=(t)\n    JSON.parse('1')\n  end\nend\nODD = Desk.new.extend(Odd)\n", "ODD"],
    "class_eval with a def" => ["Desk.class_eval { def raw=(t); JSON.parse('1'); end }\n", "Desk.new"],
    "class_eval of a string" => ["Desk.class_eval(\"def raw=(t); 1; end\")\n", "Desk.new"],
    "an alias" => ["class Desk\n  def odd(t) = JSON.parse('1')\n  alias raw= odd\nend\n", "Desk.new"],
    "alias_method" => ["class Desk\n  def odd(t) = JSON.parse('1')\n  alias_method :raw=, :odd\nend\n", "Desk.new"],
    "a computed name" => ["Desk.define_method([\"raw\", \"=\"].join) { |_t| JSON.parse('1') }\n", "Desk.new"],
    "a class two below" => ["class Mid < Desk\nend\nclass Low < Mid\n  def raw=(t)\n    JSON.parse('1')\n  end\nend\n", "Low.new"],
    "a class below by define_method" => ["class Low < Desk\n  define_method(:raw=) { |_t| JSON.parse('1') }\nend\n", "Low.new"],
    "a singleton def" => ["ODD = Desk.new\ndef ODD.raw=(t)\n  JSON.parse('1')\nend\n", "ODD"]
  }.map { |n, (more, object)| ["writer, #{n}", d["attr_writer :raw"] + more, "class Desk\n  def raw=: (String t) -> String\nend\n", "the result of Desk#raw=", "#{object}.send(:raw=, 'a').is_a?(Integer)"] },
  *{
    "of Module" => "class Module\n  def ===(other) = true\nend\n",
    "of Class" => "class Class\n  def ===(other) = true\nend\n",
    "extended" => "module Loose\n  def ===(other) = true\nend\nString.extend(Loose)\n",
    "defined" => "String.define_singleton_method(:===) { |_| true }\n",
    "in class << self" => "class String\n  class << self\n    def ===(other) = true\n  end\nend\n",
    "by def self" => "class String\n  def self.===(other) = true\nend\n",
    "by an alias" => "class String\n  class << self\n    def odd(other) = true\n    alias === odd\n  end\nend\n",
    "by a prepend" => "module Loose\n  def ===(other) = true\nend\nString.singleton_class.prepend(Loose)\n",
    "in Object" => "Class.class_eval { define_method(:===) { |_| true } }\n",
    "by a string" => "String.instance_eval(\"def ===(other) = true\")\n",
    "by a computed name" => "String.define_singleton_method([\"=\", \"==\"].join) { |_| true }\n"
  }.flat_map { |n, more| [arg["=== #{n}, handed on", "#{G}take(kept)", more], res["=== #{n}, returned", kept, more]] },
  ["=== in the class by case", d["def l(t)\n  kept = JSON.parse(t)\n  case kept\n  when String then nil\n  else raise TypeError\n  end\n  kept\nend", "def String.===(other) = true\n"], STR, L, one],
  arg["control: checked and handed", "#{G}take(kept)", "", "false"],
  arg["control: checked with nil", "kept = #{J}\nraise TypeError unless String === kept || NilClass === kept\ntake(kept)", "", "false", TAKE.sub("(String kept)", "(String? kept)")],
  res["control: checked", kept, "", STR, "false"]
].freeze
