# frozen_string_literal: true

# Writes of an attribute of CurrentAttributes by a key or a name that the text
# does not give. Each may write every attribute of the app, so these forms have
# a copy of the shop apart from reader_shop_cases.rb. In the form of bin/probe.
OWN = "class NowN < ActiveSupport::CurrentAttributes\n  attribute :shopper_n\nend\n"
BUYER = "class BuyerN\n  def badge_n = 1\nend\n"
ODD = "class OddN\n  def badge_n = :odd\nend\n"
READ = "  def badge = NowN.shopper_n.badge_n\n"
write = ->(body, value = "BuyerN.new") { "class DeskN\n  def serve\n    NowN.shopper_n = #{value}\n#{body}    badge\n  end\n\n#{READ}end\n" }
# name => [the attributes, the class that writes and reads, what Ruby gives]
FORMS = {
  "set with a hash" => [OWN, write.("    odd = { shopper_n: OddN.new }\n    return NowN.set(odd) { badge }\n"), ":odd"],
  "set with a splat" => [OWN, write.("    odd = { shopper_n: OddN.new }\n    return NowN.set(**odd) { badge }\n"), ":odd"],
  "a send of a computed name" => [OWN, write.("    NowN.public_send(\"shopper\#{\"_n\"}=\", OddN.new)\n"), ":odd"],
  "a write in a string that a local holds" => [OWN, write.("    code = \"NowN.shopper_n = OddN.new\"\n    instance_eval(code)\n"), ":odd"],
  "attributes by key" => [OWN, write.("    NowN.instance.attributes[:shopper_n] = OddN.new\n"), ":odd"],
  "attributes, kept" => [OWN, write.("    held = NowN.instance.attributes\n    held.store(:shopper_n, OddN.new)\n"), ":odd"],
  "attributes=" => [OWN, write.("    NowN.instance.send(:attributes=, { shopper_n: OddN.new })\n"), ":odd"],
  "the instance's own variable" => [OWN, write.("    NowN.instance.instance_variable_set(:@attributes, { shopper_n: OddN.new })\n"), ":odd"]
}.freeze
FILES = FORMS.each_with_index.map do |(_, (own, desk, _)), index|
  at = ("a".ord + index).chr
  fill = ->(text) { text.gsub(/\b(Now|Buyer|Odd|Desk|Loud|Low)N\b/) { "#{$1}#{at.upcase}" }.gsub(/(shopper|badge)_n\b/) { "#{$1}_#{at}" }.gsub("\"_n\"", "\"_#{at}\"") }
  { "app/models/now_#{at}.rb" => fill.(own), "app/models/buyer_#{at}.rb" => fill.(BUYER), "app/models/odd_#{at}.rb" => fill.(ODD), "app/models/desk_#{at}.rb" => fill.(desk) }
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = FORMS.each_with_index.map { |(name, form), index| [name, nil, form[2], "Desk#{("a".ord + index).chr.upcase}#badge"] }.freeze
