# frozen_string_literal: true

# Writes of an attribute of CurrentAttributes that stand in a template or in a
# string, and writes into the Hash that `reset` gives. In the form of
# bin/probe.
OWN = "class NowN < ActiveSupport::CurrentAttributes\n  attribute :shopper_n\nend\n"
BUYER = "class BuyerN\n  def badge_n = 1\nend\n"
ODD = "class OddN\n  def badge_n = :odd\nend\n"
DESK = "class DeskN\n  def serve\n    NowN.shopper_n = BuyerN.new\n    badge\n  end\n\n  def badge = NowN.shopper_n.badge_n\nend\n"
serve = ->(body) { DESK.sub("    badge\n", "#{body}    badge\n") }
# name => [the attributes, the class that reads, a template, what Ruby gives]
FORMS = {
  "a reset whose value is dropped (right)" => [OWN, serve.("    if true\n      NowN.reset\n      NowN.shopper_n = BuyerN.new\n    end\n"), "<p>Now playing</p>", "1"],
  "a read in a template (right)" => [OWN, DESK, "<%= NowN.shopper_n&.badge_n %>", "1"],
  "prose that names the class (right)" => [OWN, serve.("    _said = \"NowN playing\"\n"), nil, "1"],
  "a page that shows the word (right)" => [OWN, DESK, "<a>\n  NowN\n</a>\n<%= link_to \"/\" do %>\n  NowN\n<% end %>", "1"],
  "the word with spaces that a constantize takes" => [OWN, serve.("    \"\n  NowN\n\".strip.constantize.shopper_n = OddN.new\n"), nil, ":odd"],
  "the word with spaces that an eval takes" => [OWN, serve.("    eval(\"\n  NowN\n\").shopper_n = OddN.new\n"), nil, ":odd"],
  "a write in a template" => [OWN, DESK, "<% NowN.shopper_n = OddN.new %>", ":odd"],
  "a write in a template through a string" => [OWN, DESK, "<% \"NowN\".constantize.shopper_n = OddN.new %>", ":odd"],
  "set in a template" => [OWN, DESK, "<% NowN.set(shopper_n: OddN.new) { DeskN.new.badge } %>", ":odd"],
  "a write in a string that runs" => [OWN, serve.("    eval(\"NowN.shopper_n = OddN.new\")\n"), nil, ":odd"],

  "set in a string that runs" => [OWN, serve.("    return eval(\"NowN.set(shopper_n: OddN.new) { badge }\")\n"), nil, ":odd"],
  "the Hash of a reset in brackets" => [OWN, serve.("    held = (NowN.reset)\n    held.store(:shopper_n, OddN.new)\n"), nil, ":odd"],
  "the Hash of a reset at the end of a def" => [OWN, serve.("    clean.store(:shopper_n, OddN.new)\n").sub("  def badge =", "  def clean\n    NowN.reset\n  end\n\n  def badge ="), nil, ":odd"],
  "the Hash of a reset at the end of a branch" => [OWN, serve.("    held = if true\n      NowN.reset\n    end\n    held.store(:shopper_n, OddN.new)\n"), nil, ":odd"],
  "the Hash of a reset of its own" => [OWN.sub("\nend\n", "\n\n  def clean = reset.store(:shopper_n, OddN.new)\nend\n"), serve.("    NowN.clean\n"), nil, ":odd"],
  "the Hash of a reset that a method of its own gives" => [OWN.sub("\nend\n", "\n\n  def clean\n    reset\n  end\nend\n"), serve.("    NowN.clean.store(:shopper_n, OddN.new)\n"), nil, ":odd"]
}.freeze
FILES = FORMS.each_with_index.map do |(_, (own, desk, page, _)), index|
  at = ("a".ord + index).chr
  fill = ->(text) { text.gsub(/\b(Now|Buyer|Odd|Desk)N\b/) { "#{$1}#{at.upcase}" }.gsub(/(shopper|badge)_n\b/) { "#{$1}_#{at}" } }
  files = { "app/models/now_#{at}.rb" => fill.(own), "app/models/buyer_#{at}.rb" => fill.(BUYER), "app/models/odd_#{at}.rb" => fill.(ODD), "app/models/desk_#{at}.rb" => fill.(desk) }
  page ? files.merge("app/views/desk_#{at}/show.html.erb" => fill.(page)) : files
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = FORMS.each_with_index.map { |(name, form), index| [name, nil, form[3], "Desk#{("a".ord + index).chr.upcase}#badge"] }.freeze
