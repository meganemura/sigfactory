# frozen_string_literal: true
J = "JSON.parse('\"s\"')"
JJ = "JSON.parse('1')"
S = "class Desk\n  private def paint(item) = $seen = item\nend\n"
P = "class Desk\n  def paint(item) = $seen = item\nend\n"
SIG = "class Desk\n  def paint: (Integer item) -> untyped\nend\n"
PSIG = "class Desk\n  private def paint: (Integer item) -> untyped\nend\n"
I = "item of Desk#paint"
BAD = "$seen.is_a?(String)"
FORMS = [
  ["no caller", S, PSIG, I, "Desk.new.send(:paint, 's'); #{BAD}"],
  ["no caller, public", P, SIG, I, "Desk.new.paint('s'); #{BAD}"],
  ["send literal", S + "class Other\n  def go(k) = k.send(:paint, 's')\nend\n", PSIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["send literal public", P + "class Other\n  def go(k) = k.send(:paint, 's')\nend\n", SIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["symbol to proc", P + "class Other\n  def go(k) = ['s'].each(&k.method(:paint))\nend\n", SIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["same line call and literal", P + "class Other\n  def go(k) = [:paint, k.paint(#{J})]\nend\n", SIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["same line call and literal, handed", P + "class Other\n  def go(k) = [k.public_send(:paint, 1), k.paint(#{J})]\n  def make = go(Desk.new)\nend\n", SIG, I, "Other.new.make; #{BAD}"],
  ["prefix of a line", P + "class Other\n  def go(k) = k.paint(#{J})\n" + "\n" * 35 + "  def a(k) = k.public_send(:paint, 1)\n" * 12 + "end\n", SIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["name passed", "class Desk\n  def passed(item) = $seen = item\nend\nclass Other\n  def go(k) = k.public_send(:passed, 's')\nend\n", "class Desk\n  def passed: (Integer item) -> untyped\nend\n", "item of Desk#passed", "Other.new.go(Desk.new); #{BAD}"],
  ["string name", S + "class Other\n  def go(k) = k.send('paint', 's')\nend\n", PSIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["symbol in parts", S + "class Other\n  def go(k) = k.send(:\"pa\#{'int'}\", 's')\nend\n", PSIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["writer", "class Desk\n  def paint=(item)\n    $seen = item\n  end\nend\nclass Other\n  def go(k) = k.public_send(:paint=, 's')\nend\n", "class Desk\n  def paint=: (Integer item) -> untyped\nend\n", "item of Desk#paint=", "Other.new.go(Desk.new); #{BAD}"],
  ["writer by assign", "class Desk\n  def paint=(item)\n    $seen = item\n  end\nend\nclass Other\n  def go(k) = k.paint = #{J}\nend\n", "class Desk\n  def paint=: (Integer item) -> untyped\nend\n", "item of Desk#paint=", "Other.new.go(Desk.new); #{BAD}"],
  ["attr_writer", "class Desk\n  attr_writer :paint\n  def paint = @paint\nend\n", "class Desk\n  @paint: Integer\n  def paint=: (Integer item) -> Integer\n  def paint: () -> Integer\nend\n", "item of Desk#paint=", "k = Desk.new; k.paint = 's'; k.paint.is_a?(String)"],
  ["initialize", "class Desk\n  def initialize(item)\n    $seen = item\n  end\nend\n", "class Desk\n  def initialize: (Integer item) -> void\nend\n", "item of Desk#initialize", "Desk.new('s'); #{BAD}"],
  ["initialize by send", "class Desk\n  def initialize(item)\n    $seen = item\n  end\nend\nclass Other\n  def go(k) = k.public_send(:new, 's')\nend\n", "class Desk\n  def initialize: (Integer item) -> void\nend\n", "item of Desk#initialize", "Other.new.go(Desk); #{BAD}"],
  ["singleton", "class Desk\n  def self.paint(item) = $seen = item\n  def paint(item) = item\nend\n", "class Desk\n  def self.paint: (Integer item) -> untyped\n  def paint: (Integer item) -> Integer\nend\n", "item of Desk.paint", "Desk.paint('s'); #{BAD}"],
  ["private singleton", "class Desk\n  def self.paint(item) = $seen = item\n  private_class_method :paint\nend\n", "class Desk\n  def self.paint: (Integer item) -> untyped\nend\n", "item of Desk.paint", "Desk.send(:paint, 's'); #{BAD}"],
  ["two defs", "class Desk\n  private\n  def paint(item) = item\n  def paint(item) = $seen = item\nend\n", PSIG, I, "Desk.new.send(:paint, 's'); #{BAD}"],
  ["define_method", "class Desk\n  define_method(:paint) { |item| $seen = item }\n  private :paint\nend\n", PSIG, I, "Desk.new.send(:paint, 's'); #{BAD}"],
  ["alias", "class Desk\n  def draw(item) = $seen = item\n  alias paint draw\nend\n", "class Desk\n  def draw: (untyped item) -> untyped\n  def paint: (Integer item) -> untyped\nend\n", I, "Desk.new.paint('s'); #{BAD}"],
  ["class below", S + "class Low < Desk\n  def go = paint('s')\nend\n", PSIG, I, "Low.new.go; #{BAD}"],
  ["class below typed no", S + "class Low < Desk\n  def go = paint(#{J})\nend\n", PSIG, I, "Low.new.go; #{BAD}"],
  ["keyword", "class Desk\n  private def paint(item:) = $seen = item\nend\n", "class Desk\n  private def paint: (item: Integer) -> untyped\nend\n", I, "Desk.new.send(:paint, item: 's'); #{BAD}"],
  ["module", "module Tray\n  private def paint(item) = $seen = item\nend\nclass Desk\n  include Tray\nend\n", "module Tray\n  private def paint: (Integer item) -> untyped\nend\nclass Desk\n  include Tray\nend\n", "item of Tray#paint", "Desk.new.send(:paint, 's'); #{BAD}"],
  ["module calls", "module Tray\n  private def paint(item) = $seen = item\nend\nclass Desk\n  include Tray\n  def go = paint(#{J})\nend\n", "module Tray\n  private def paint: (Integer item) -> untyped\nend\nclass Desk\n  include Tray\nend\n", "item of Tray#paint", "Desk.new.go; #{BAD}"],
  ["default", "class Desk\n  private def paint(item = #{J}) = $seen = item\n  public def go = paint\nend\n", "class Desk\n  private def paint: (?Integer item) -> untyped\n  def go: () -> untyped\nend\n", I, "Desk.new.go; #{BAD}"],
  ["template name in the path", S + "class Other\n  def go(k) = k.instance_exec(#{J}) { |v| paint(v) }\nend\n", PSIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["unread and called", S + "class Other\n  def go(k) = k.instance_eval { paint(#{J}) }\nend\n", PSIG, I, "Other.new.go(Desk.new); #{BAD}"],
  ["struct", "Row = Struct.new(:paint)\n", "class Row < Struct[untyped]\n  def self.new: (Integer paint) -> Row\n  def paint: () -> Integer\nend\n", "the result of Row#paint", "Row.new('s').paint.is_a?(String)"],
  ["holds", S + "class Desk\n  def go = paint(1)\nend\n", PSIG, I, "Desk.new.go; #{BAD}"],
]
