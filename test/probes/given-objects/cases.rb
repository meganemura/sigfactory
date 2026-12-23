# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A module that code gives to one object runs its methods on a class that no class statement joins with it.
# That class may answer a call on self ahead of the method that the checker reads.
FMT = "module Fmt\n  def label = to_s\n  def sized = [inspect].first\nend\n"
CARD = "class Card\n  def to_s = 7\n  def inspect = 7\nend\n"
CASES = {
  "extend in a def" => ["class Card\n  def show = extend(Fmt).label\nend\n", "Card.new.show"],
  "extend on a local" => ["def show(card) = card.extend(Fmt).label\n", "show(Card.new)"],
  "extend on a constant's object" => ["KIT = Card.new\nKIT.extend(Fmt)\n", "KIT.label"],
  "extend on a new object" => ["KIT = Card.new.extend(Fmt)\n", "KIT.label"],
  "include on the object's own class" => ["class Card\n  def initialize = singleton_class.include(Fmt)\nend\n", "Card.new.label"],
  "a late include" => ["class Card\n  def self.loud = include(Fmt)\nend\n", "Card.loud; Card.new.label"],
  "extend by send" => ["def show(card) = card.send(:extend, Fmt).label\n", "show(Card.new)"],
  "extend_object" => ["def show(card) = Fmt.send(:extend_object, card).label\n", "show(Card.new)"],
  "through a module that holds it" => ["module Loud\n  include Fmt\nend\ndef show(card) = card.extend(Loud).label\n", "show(Card.new)"],
  "a module that the text does not name" => ["def show(card, mod) = card.extend(mod).label\n", "show(Card.new, Fmt)"],
  "a body by attr_reader" => ["class Card\n  attr_reader :to_s\n  def initialize = @to_s = 7\nend\ndef show(card) = card.extend(Fmt).label\n", "show(Card.new)"],
  "a body by define_method" => ["Card.define_method(:to_s) { 7 }\ndef show(card) = card.extend(Fmt).label\n", "show(Card.new)"]
}.map { |name, (code, value)| [name, "#{FMT}#{CARD}#{code}", value, "Fmt#label"] } + [
  ["in a list", "#{FMT}#{CARD}def show(card) = card.extend(Fmt).sized\n", "show(Card.new)", "Fmt#sized"],
  # Controls: nothing gives the module to an object, and nothing answers the name.
  ["no object gets it", "#{FMT}#{CARD}class Order\n  include Fmt\nend\n", "Order.new.label", "Fmt#label"],
  ["no class answers the name", "#{FMT}class Card\nend\ndef show(card) = card.extend(Fmt).label\n", "show(Card.new)", "Fmt#label"]
]
