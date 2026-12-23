# frozen_string_literal: true

# What a call on an attribute of CurrentAttributes gives. The type comes from
# every write of the attribute, so a write that no row of the checker shows
# must take it away. In the form of bin/probe. Each form has a class and
# attributes of its own, since one open way in would hide what another does.
OWN = "class NowN < ActiveSupport::CurrentAttributes\n  attribute :shopper_n\nend\n"
BUYER = "class BuyerN\n  def badge_n = 1\nend\n"
ODD = "class OddN\n  def badge_n = :odd\nend\n"
READ = "  def badge = NowN.shopper_n.badge_n\n"
write = ->(body, value = "BuyerN.new") { "class DeskN\n  def serve\n    NowN.shopper_n = #{value}\n#{body}    badge\n  end\n\n#{READ}end\n" }
# name => [the attributes, the class that writes and reads, what Ruby gives]
FORMS = {
  "a plain write (right)" => [OWN, write.(""), "1"],
  "two classes" => [OWN, write.("    NowN.shopper_n = OddN.new\n"), ":odd"],
  "set with a key" => [OWN, write.("    return NowN.set(shopper_n: OddN.new) { badge }\n"), ":odd"],
  "set with a hash" => [OWN, write.("    odd = { shopper_n: OddN.new }\n    return NowN.set(odd) { badge }\n"), ":odd"],
  "set with a splat" => [OWN, write.("    odd = { shopper_n: OddN.new }\n    return NowN.set(**odd) { badge }\n"), ":odd"],
  "with" => [OWN, write.("    return NowN.instance.with(shopper_n: OddN.new) { badge }\n"), ":odd"],
  "a send of a computed name" => [OWN, write.("    NowN.public_send(\"shopper\#{\"_n\"}=\", OddN.new)\n"), ":odd"],
  "attributes by key" => [OWN, write.("    NowN.instance.attributes[:shopper_n] = OddN.new\n"), ":odd"],
  "attributes, kept" => [OWN, write.("    held = NowN.instance.attributes\n    held.store(:shopper_n, OddN.new)\n"), ":odd"],
  "attributes=" => [OWN, write.("    NowN.instance.send(:attributes=, { shopper_n: OddN.new })\n"), ":odd"],
  "the instance's own variable" => [OWN, write.("    NowN.instance.instance_variable_set(:@attributes, { shopper_n: OddN.new })\n"), ":odd"],
  "a default" => [OWN.sub(":shopper_n\n", ":shopper_n, default: -> { OddN.new }\n"), write.("    NowN.reset\n"), ":odd"],
  "a default in a class_eval" => [OWN, write.("    NowN.reset\n").sub("class DeskN\n", "NowN.class_eval { attribute :shopper_n, default: -> { OddN.new } }\nclass DeskN\n"), ":odd"],
  "a reader of its own" => [OWN.sub("\nend\n", "\n\n  def shopper_n = OddN.new\nend\n"), write.(""), ":odd"],
  "a reader of its own on the class" => [OWN.sub("\nend\n", "\n\n  def self.shopper_n = OddN.new\nend\n"), write.(""), ":odd"],
  "a reader on the instance" => [OWN, write.("    def (NowN.instance).shopper_n = OddN.new\n"), ":odd"],
  "a reader that define_method makes" => [OWN, write.("    NowN.define_method(\"shopper\#{\"_n\"}\") { OddN.new }\n"), ":odd"],
  "a module prepended later" => ["module LoudN\n  def shopper_n = OddN.new\nend\n#{OWN}", write.("    NowN.prepend(LoudN)\n"), ":odd"],
  "a writer that hands its value on (right)" => [OWN.sub("\nend\n", "\n\n  def shopper_n=(one)\n    super\n    @seen = one\n  end\nend\n"), write.(""), "1"],
  "a writer that makes a value of its own" => [OWN.sub("\nend\n", "\n\n  def shopper_n=(one)\n    super(OddN.new)\n  end\nend\n"), write.(""), ":odd"],
  "a writer that writes by key after" => [OWN.sub("\nend\n", "\n\n  def shopper_n=(one)\n    super\n    attributes[:shopper_n] = OddN.new\n  end\nend\n"), write.(""), ":odd"],
  "a writer defined again" => [OWN.sub("\nend\n", "\n\n  def shopper_n=(one)\n    super\n  end\nend\n"), write.("").sub("class DeskN\n", "NowN.class_eval { define_method(:shopper_n=) { |one| super(OddN.new) } }\nclass DeskN\n"), ":odd"],
  "a class below with a writer" => ["#{OWN}class LowN < NowN\n  def shopper_n=(one)\n    super(OddN.new)\n  end\nend\n", "class DeskN\n  def serve\n    NowN.shopper_n = BuyerN.new\n    LowN.shopper_n = BuyerN.new\n    NowN.shopper_n.badge_n\n    badge\n  end\n\n  def badge = LowN.shopper_n.badge_n\nend\n", ":odd"],
  "a value of a class below" => [OWN, write.("    NowN.shopper_n = Class.new(BuyerN) { def badge_n = :odd }.new\n"), ":odd"],
  "a singleton method on the value" => [OWN, write.("    NowN.shopper_n.define_singleton_method(:badge_n) { :odd }\n"), ":odd"]
}.freeze
FILES = FORMS.each_with_index.map do |(_, (own, desk, _)), index|
  at = ("a".ord + index).chr
  fill = ->(text) { text.gsub(/\b(Now|Buyer|Odd|Desk|Loud|Low)N\b/) { "#{$1}#{at.upcase}" }.gsub(/(shopper|badge)_n\b/) { "#{$1}_#{at}" }.gsub("\"_n\"", "\"_#{at}\"") }
  { "app/models/now_#{at}.rb" => fill.(own), "app/models/buyer_#{at}.rb" => fill.(BUYER), "app/models/odd_#{at}.rb" => fill.(ODD), "app/models/desk_#{at}.rb" => fill.(desk) }
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = FORMS.each_with_index.map { |(name, form), index| [name, nil, "Desk#{at = ("a".ord + index).chr.upcase}.new.serve", "Desk#{at}#badge"] }.freeze
