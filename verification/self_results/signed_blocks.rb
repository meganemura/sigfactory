# frozen_string_literal: true

# A block whose other self only a signature of the project's own says, in
# every way a signature may write it. Cases for bin/probe.
CODE = "class Reg\n  def zed = 1\n  def on(&run) = instance_exec(&run)\n  alias at on\nend\n"
def self.one(name, sig, body, call, target) = [name, { "probe.rb" => "#{CODE}class Q\n  def zed = :odd\n#{body.lines.map { "  #{_1}" }.join}end\n", "sig/reg.rbs" => "class Reg\n  def zed: () -> Integer\n#{sig.lines.map { "  #{_1}" }.join}\nend\n" }, call, target]
ME = "def get\n  me = self\n  v = Reg.new.%s\n  v\nend\n"
GET = ["Q.new.get", "Q#get"].freeze
ON = "def on: [T] () { () [self: Reg] -> T } -> T"
HANDED = "def take(x) = x\ndef first = take(5)\ndef get\n  me = self\n  Reg.new.%s\n  1\nend\n"
CASES = [
  one("control: a def, no me", ON, "def get\n  v = Reg.new.on { zed }\n  v\nend\n", *GET),
  one("a def", ON, format(ME, "on { me }"), *GET),
  one("a def, a call", ON, format(ME, "on { me.zed }"), *GET),
  one("a def, spaces", "def on: [T] () { () [ self: Reg ] -> T } -> T", format(ME, "on { me }"), *GET),
  one("a def, a space before the colon", "def on: [T] () { () [self : Reg] -> T } -> T", format(ME, "on { me }"), *GET),
  one("a def, two lines", "def on: [T] () {\n  () [\n    self: Reg\n  ] -> T\n} -> T", format(ME, "on { me }"), *GET),
  one("a second overload", "def on: (Integer) -> nil\n      | [T] () { () [self: Reg] -> T } -> T", format(ME, "on { me }"), *GET),
  one("an alias in the signature", "#{ON}\nalias at on", format(ME, "at { me }"), *GET),
  one("an alias in the signature, a call", "#{ON}\nalias at on", format(ME, "at { me.zed }"), *GET),
  one("an alias in the signature, me passed on", "#{ON}\nalias at on", format(HANDED, "at { me.take(:odd) }"), "(Q.new.first; Q.new.take(:odd))", "Q#take"),
  one("a mixin's", "include _Runs\ninterface _Runs\n  #{ON}\nend", format(ME, "on { me }"), *GET),
  one("an attribute's name in front", "attr_reader x: Integer\n#{ON}", format(ME, "on { me }"), *GET),
  one("me passed on", ON, format(HANDED, "on { me.take(:odd) }"), "(Q.new.first; Q.new.take(:odd))", "Q#take"),
].freeze
