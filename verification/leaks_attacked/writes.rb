# frozen_string_literal: true

# Writes of a wrong value to a variable with a hand-written type, one beside
# another, so that a list that names some of the lines must not hide the rest.
FORMS = [] unless defined?(FORMS)
FORMS.clear
WS = "class Desk\n  @tone: String\nend\n"
w = lambda do |name, body, run, more: "", sig: WS, subject: "@tone of Desk"|
  FORMS << [name, "class Desk\n  def initialize = @tone = \"red\"\n  def tone = @tone\n#{body.gsub(/^(?=.)/, "  ")}end\n#{more}", sig, subject, run]
end
one = "def fill = @tone = 1\n"
bad = ->(call) { "d = Desk.new; #{call}; d.instance_variable_get(:@tone).is_a?(Integer)" }
w["one write", one, bad["d.fill"]]
w["two writes", one + "def reset = @tone = 2\n", bad["d.reset"]]
w["and below", one, "d = Low.new; d.low; d.instance_variable_get(:@tone) == 3", more: "class Low < Desk\n  def low = @tone = 3\nend\n"]
w["only below", "", "d = Low.new; d.low; d.instance_variable_get(:@tone) == 3", more: "class Low < Desk\n  def low = @tone = 3\nend\n"]
w["and in a module", "include Toned\n" + one, bad["d.mod"], more: "", sig: WS]
FORMS.last[1] = "module Toned\n  def mod = @tone = 4\nend\n" + FORMS.last[1]
w["only in a module", "include Toned\n", bad["d.mod"]]
FORMS.last[1] = "module Toned\n  def mod = @tone = 4\nend\n" + FORMS.last[1]
w["and by name", one + "def named = instance_variable_set(:@tone, 5)\n", bad["d.named"]]
w["only by name", "def named = instance_variable_set(:@tone, 5)\n", bad["d.named"]]
w["and by name outside", one, bad["Else.go(d)"], more: "class Else\n  def self.go(desk) = desk.instance_variable_set(:@tone, 5)\nend\n"]
w["and by a writer", "attr_writer :tone\n" + one, bad["Else.go(d)"], more: "class Else\n  def self.go(desk) = desk.tone = 6\nend\n"]
w["only by a writer", "attr_writer :tone\n", bad["Else.go(d)"], more: "class Else\n  def self.go(desk) = desk.tone = 6\nend\n"]
w["two types", one + "def sym = @tone = :a\n", "d = Desk.new; d.sym; d.tone == :a"]
w["a parameter", one + "def put(x) = @tone = x\ndef go = put(7)\nprivate :put\n", bad["d.go"]]
w["two on a line", "def both = (@tone = 1; @tone = 2)\n", bad["d.both"]]
w["a multiple write", "def many\n  @tone, @other = 1, 2\nend\n", bad["d.many"]]
w["a multiple write beside", one + "def many\n  @tone, @other = 1, 2\nend\n", bad["d.many"]]
w["||=", "def fill = @tone ||= 1\ndef clear = @tone = nil\n", bad["d.clear; d.fill"]]
w["+=", "def add = @tone = @tone.size\ndef more = @tone += 1\n", bad["d.add"]]
w["a rescue", "def many\n  raise \"a\"\nrescue => @tone\nend\n" + one, "d = Desk.new; d.many; d.tone.is_a?(RuntimeError)"]
w["a list", "def fill = @tone = [1]\n", "d = Desk.new; d.fill; d.tone == [1]"]
w["a list with something untyped", one + "def fill2(x) = @tone = [x]\n", "d = Desk.new; d.fill2(1); d.tone == [1]"]
w["nil and Integer", one + "def clear = @tone = nil\n", "d = Desk.new; d.clear; d.tone.nil?"]
w["only nil", "def clear = @tone = nil\n", "d = Desk.new; d.clear; d.tone.nil?"]
w["one of the class", "class << self\n  def fill = @tone = 1\nend\n" + one, bad["d.fill"]]
w["the class itself", "def self.fill = @tone = 1\ndef self.also = @tone = 2\ndef self.start = @tone = \"a\"\n", "Desk.fill; Desk.instance_variable_get(:@tone) == 1", sig: "class Desk\n  self.@tone: String\nend\n", subject: "@tone of Desk itself"]
w["a second body", one, bad["d.again"], more: "class Desk\n  def again = @tone = 8\nend\n"]
w["in a class_eval", one, bad["d.eval1"], more: "Desk.class_eval do\n  def eval1 = @tone = 8\nend\n"]
w["in an instance_eval", one, bad["Else.go(d)"], more: "class Else\n  def self.go(desk) = desk.instance_eval { @tone = 9 }\nend\n"]
w["a wide type", one, bad["d.fill"], sig: "class Desk\n  @tone: String | Symbol\nend\n"]
w["a branch", "def pick(x) = @tone = (x ? 1 : \"a\")\n", bad["d.pick(true)"]]
w["a branch with nil", "def pick(x) = @tone = (x ? 1 : nil)\n", bad["d.pick(true)"]]
w["a true class below Integer", "def fill = @tone = 1.0\n" + one, "d = Desk.new; d.fill; true"]
w["control", "def fill = @tone = \"b\"\n", "d = Desk.new; d.fill; d.tone.is_a?(Integer)"]
# The other owners again, where no nil keeps the row with no place.
may = "class Desk\n  @tone: String?\nend\n"
w["and below, may be nil", one, "d = Low.new; d.low; d.instance_variable_get(:@tone) == 3", more: "class Low < Desk\n  def low = @tone = 3\nend\n", sig: may]
w["and above", one, "d = Desk.new; d.up; d.instance_variable_get(:@tone) == 3"]
FORMS.last[1] = "class Top\n  def up = @tone = 3\nend\n" + FORMS.last[1].sub("class Desk", "class Desk < Top")
w["and in a module of the class below", one, "d = Low.new; d.mod; d.instance_variable_get(:@tone) == 4", more: "module Toned\n  def mod = @tone = 4\nend\nclass Low < Desk\n  include Toned\nend\n", sig: may]
w["and in two modules", "include Toned, Other\n" + one, bad["d.oth"]]
FORMS.last[1] = "module Toned\n  def mod = @tone = 4\nend\nmodule Other\n  def oth = @tone = 5\nend\n" + FORMS.last[1]
w["the module's own line", "include Toned\n" + one, bad["d.mod"], sig: "module Toned\n  @tone: String\nend\nclass Desk\n  include Toned\nend\n", subject: "@tone of Toned"]
FORMS.last[1] = "module Toned\n  def mod = @tone = 4\nend\n" + FORMS.last[1]
w["and &&=", one + "def also = @tone &&= 2\n", bad["d.also"]]
w["only &&=", "def also = @tone &&= 2\n", bad["d.also"]]
w["and an operator", one + "def len = @tone -= 1\n", bad["d.fill; d.len"]]
w["and a multiple write in a block", one + "def all\n  [1].each { |i| @tone, @b = i, 2 }\nend\n", bad["d.all"]]
w["and in a branch of in", one + "def pat(x)\n  case x\n  in Integer then @tone = 5\n  end\nend\n", bad["d.pat(1)"]]
w["and a loop", one + "def all\n  for @tone in [1] do end\nend\n", bad["d.all"]]
