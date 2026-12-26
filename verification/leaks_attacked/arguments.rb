# frozen_string_literal: true

d = ->(body) { "class Desk\n#{body.gsub(/^/, "  ")}\nend\n" }
A = "v of Desk#take"
# Each caller hands `take` something else than the Integer of the line; the
# method keeps what it got in a global that is written nowhere else.
T = "def take(v)\n  $got = v\n  1\nend\n"
S = "def take: (Integer v) -> Integer"
c = ->(name, code, run, sig: S, take: T, subject: A, wrong: "!$got.is_a?(Integer)", rest: "", more: "") { [name, "#{d[take + code]}#{rest}", "#{d["#{sig}\n#{more}"]}", subject, "#{run}; #{wrong}"] }
FORMS = [
  c["plain untyped", "def go = take(JSON.parse('\"s\"'))", "Desk.new.go"],
  c["send", "def go = send(:take, \"s\")", "Desk.new.go"],
  c["send by a value", "def go(n) = public_send(n, \"s\")", "Desk.new.go(:take)"],
  c["method object", "def go = method(:take).call(\"s\")", "Desk.new.go"],
  c["method to block", "def go = [\"s\"].each(&method(:take))", "Desk.new.go"],
  c["bind_call", "def go = Desk.instance_method(:take).bind_call(self, \"s\")", "Desk.new.go"],
  c["symbol to proc", "def go = [[self, \"s\"]].each { |k, v| :take.to_proc.call(k, v) }", "Desk.new.go"],
  c["splat", "def go = take(*JSON.parse('[\"s\"]'))", "Desk.new.go"],
  c["receiver untyped", "def go(k) = k.take(\"s\")", "Desk.new.go(Desk.new)"],
  c["receiver untyped, splat", "def go(k, l) = k.take(*l)", "Desk.new.go(Desk.new, [\"s\"])"],
  c["receiver untyped, untyped", "def go(k, l) = k.take(l)", "Desk.new.go(Desk.new, \"s\")"],
  c["safe call", "def go(k) = k&.take(\"s\")", "Desk.new.go(Desk.new)"],
  c["nil from a list", "def go = take([1].find { _1 > 3 })", "Desk.new.go"],
  c["index past the end", "def go = take([1][3])", "Desk.new.go"],
  c["super from below", "", "Low.new.take(1)", rest: "class Low < Desk\n  def take(v) = super(JSON.parse('\"s\"'))\nend\n"],
  c["bare super from below", "", "Low.new.go", rest: "class Low < Desk\n  def take(v) = super\n  def go = take(\"s\")\nend\n"],
  c["super after a write", "", "Low.new.take(1)", rest: "class Low < Desk\n  def take(v)\n    v = JSON.parse('\"s\"')\n    super\n  end\nend\n"],
  c["alias", "alias grab take\ndef go = grab(\"s\")", "Desk.new.go"],
  c["alias with untyped", "alias grab take\ndef go = grab(JSON.parse('\"s\"'))", "Desk.new.go"],
  c["forwarded", "def go(...) = take(...)\ndef run = go(\"s\")", "Desk.new.run"],
  c["default", "", "Desk.new.take", take: "def take(v = JSON.parse('\"s\"'))\n  $got = v\n  1\nend\n", sig: "def take: (?Integer v) -> Integer"],
  c["default nil", "", "Desk.new.take", take: "def take(v = nil)\n  $got = v\n  1\nend\n", sig: "def take: (?Integer v) -> Integer"],
  c["keyword", "def go = take(v: JSON.parse('\"s\"'))", "Desk.new.go", take: "def take(v:)\n  $got = v\n  1\nend\n", sig: "def take: (v: Integer) -> Integer"],
  c["keyword splat", "def go(h) = take(**h)", "Desk.new.go({ v: \"s\" })", take: "def take(v:)\n  $got = v\n  1\nend\n", sig: "def take: (v: Integer) -> Integer"],
  c["written again inside", "def go = take(1)", "Desk.new.go", take: "def take(v)\n  v = JSON.parse('\"s\"')\n  $got = v\n  1\nend\n"],
  c["block written again", "def go = take(1)", "Desk.new.go", take: "def take(v)\n  [1].each { v = \"s\" }\n  $got = v\n  1\nend\n"],
  c["list of untyped", "def go = take([JSON.parse('\"s\"')])", "Desk.new.go", sig: "def take: (Array[Integer] v) -> Integer", wrong: "!$got.all?(Integer)"],
  c["list filled behind", "def go\n  l = [1]\n  l << JSON.parse('\"s\"')\n  take(l)\nend", "Desk.new.go", sig: "def take: (Array[Integer] v) -> Integer", wrong: "!$got.all?(Integer)"],
  c["list variable filled", "def go\n  @l = [1]\n  @l << JSON.parse('\"s\"')\n  take(@l)\nend", "Desk.new.go", sig: "def take: (Array[Integer] v) -> Integer\n@l: Array[Integer]", wrong: "!$got.all?(Integer)", subject: "@l of Desk"],
  c["hash of untyped", "def go = take({ a: JSON.parse('\"s\"') })", "Desk.new.go", sig: "def take: (Hash[Symbol, Integer] v) -> Integer", wrong: "!$got.values.all?(Integer)"],
  c["list of nil", "def go = take([1, nil])", "Desk.new.go", sig: "def take: (Array[Integer] v) -> Integer", wrong: "!$got.all?(Integer)"],
  c["list changed inside", "def go = take([1])", "Desk.new.go", take: "def take(v)\n  v << JSON.parse('\"s\"')\n  $got = v\n  1\nend\n", sig: "def take: (Array[Integer] v) -> Integer", wrong: "!$got.all?(Integer)"],
  c["constructor", "def self.go = new(JSON.parse('\"s\"'))", "Desk.go", take: "def initialize(v)\n  $got = v\nend\n", sig: "def initialize: (Integer v) -> void", subject: "v of Desk#initialize"],
  c["constructor below", "", "Low.make(\"s\")", take: "def initialize(v)\n  $got = v\nend\n", sig: "def initialize: (Integer v) -> void", subject: "v of Desk#initialize", rest: "class Low < Desk\n  def self.make(x) = new(x)\nend\n"],
  c["constructor by a class value", "def again = self.class.new(JSON.parse('\"s\"'))", "Desk.new(1).again", take: "def initialize(v)\n  $got = v\nend\n", sig: "def initialize: (Integer v) -> void", subject: "v of Desk#initialize"],
  c["constructor of an unknown class", "def self.build(k) = k.new(\"s\")", "Desk.build(Desk)", take: "def initialize(v)\n  $got = v\nend\n", sig: "def initialize: (Integer v) -> void", subject: "v of Desk#initialize"],
  c["constructor by name", "def self.build = Object.const_get(\"Desk\").new(\"s\")", "Desk.build", take: "def initialize(v)\n  $got = v\nend\n", sig: "def initialize: (Integer v) -> void", subject: "v of Desk#initialize"],
  c["private with a caller", "def go = take(JSON.parse('\"s\"'))\nprivate :take", "Desk.new.go"],
  c["public, nobody calls", "", "Desk.new.take(\"s\")"],
  c["Struct member", "Row = Struct.new(:v)\ndef go = $got = Row.new(\"s\").v", "Desk.new.go", sig: S + "\nclass Row < Struct[untyped]\n  attr_accessor v: Integer\nend", subject: "v of Desk::Row"],
  c["alias in the signature", "def y = \"s\"\ndef x = 1\ndef go = $got = y", "Desk.new.go", sig: S + "\ndef x: () -> Integer\nalias y x", subject: "the result of Desk#y"],
  c["block value", "def go = take(yield)", "Desk.new.go { \"s\" }"],
  c["block value typed by hand", "def go = take(yield)\ndef run = go { JSON.parse('\"s\"') }", "Desk.new.run", more: "def go: () { () -> Integer } -> Integer", subject: "what the block of Desk#go gives"],
].freeze
