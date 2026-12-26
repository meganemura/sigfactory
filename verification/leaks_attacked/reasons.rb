# frozen_string_literal: true

# What the row says of a check that does not count, and writes from a file
# that no check reads. The advice has to hold when it is followed.
load File.expand_path("entry_replaced.rb", __dir__)
FORMS.clear
NEST = ->(test, type = "Card", more = "") { "module Shop\n  class Card\n  end\n  class Desk\n    def take(item)\n      raise unless #{test} === item\n      $seen = item\n    end\n  end\nend\n#{more}" }
NSIG = ->(type) { "module Shop\n  class Card\n  end\n  class Desk\n    def take: (#{type} item) -> untyped\n  end\nend\n" }
NI = "item of Shop::Desk#take"
NR = "(Shop::Desk.new.take(7) rescue 0); $seen == 7"
{ "Card" => "Card", "Card, full name" => "::Shop::Card", "Card, half name" => "Shop::Card" }.each { |n, t| FORMS << ["nested: #{n}", NEST["Card"], NSIG[t], NI, NR] }
FORMS << ["nested: ::Shop::Card checked", NEST["::Shop::Card"], NSIG["Card"], NI, NR]
FORMS << ["nested: both a top and a nested Card", "class Card\nend\n" + NEST["Card"], "class Card\nend\n" + NSIG["Card"], NI, NR]
FORMS << ["nested: a top Card is the type", "class Card\nend\n" + NEST["Card"], "class Card\nend\n" + NSIG["::Card"], NI, "Shop::Desk.new.take(Shop::Card.new); $seen.is_a?(Shop::Card)"]
MIX = "class Parser\nend\nclass Desk\n  include JSON\n  def take(item)\n    raise unless Parser === item\n    $seen = item\n  end\nend\n"
MSIG = "class Parser\nend\nclass Desk\n  def take: (Parser item) -> untyped\nend\n"
FORMS << ["mixin: short", MIX, MSIG, I, "Desk.new.take(JSON::Parser.allocate); $seen"]
FORMS << ["mixin: as advised", MIX.sub("Parser ===", "::Parser ==="), MSIG, I, "(Desk.new.take(JSON::Parser.allocate) rescue 0); $seen"]
FORMS << ["body: below", T + "class Low < Desk\n  #{BAD}\nend\n", S, I, LOW]

KT = "class Desk\n  attr_reader :item\n  def initialize(item)\n    #{G}\n    @item = item\n  end\nend\n"
KS = "class Desk\n  @item: String\n  def item: () -> untyped\n  def initialize: (untyped item) -> void\nend\n"
KI = "@item of Desk"
SET = "k = Desk.new('a'); fill(k); k.item == 7"
{ "||=" => "def fill(k) = k.instance_eval { @item = nil; @item ||= 7 }\n", "a list target" => "def fill(k) = k.instance_eval { @item, = [7] }\n", "a computed name" => "def fill(k) = k.instance_variable_set([\"@it\", \"em\"].join, 7)\n",
  "send" => "def fill(k) = k.send(:instance_variable_set, :@item, 7)\n", "a method object" => "def fill(k) = k.method(:instance_variable_set).call(\"@item\", 7)\n", "a text" => "def fill(k) = k.instance_eval(\"@item = 7\")\n",
  "a computed text" => "def fill(k) = k.instance_eval([\"@item\", \"7\"].join(\" = \"))\n", "a writer by send" => "Desk.send(:attr_accessor, :item)\ndef fill(k) = k.item = 7\n", "a writer by a computed name" => "Desk.attr_writer([\"it\", \"em\"].join)\ndef fill(k) = k.item = 7\n",
  "a rescue" => "def fill(k) = k.instance_eval { begin; raise \"a\"; rescue => @item; @item = 7; end }\n", "a for" => "def fill(k) = k.instance_eval { for @item in [7] do end }\n", "class_eval" => "Desk.class_eval { def fill! = @item = 7 }\ndef fill(k) = k.fill!\n",
  "another initialize" => "def fill(k) = k.send(:initialize, 'b').then { k.instance_variables.each { |n| k.instance_variable_set(n, 7) } }\n", "remove" => "def fill(k) = (k.remove_instance_variable(:@item); k.instance_exec(7) { |v| @item = v })\n" }.each do |name, text|
  %w[test/t.rb Rakefile bin/t].each { |path| FORMS << ["outside, #{path}: #{name}", { "lib/desk.rb" => KT, path => (path == "bin/t" ? "#!/usr/bin/env ruby\n" : "") + text }, KS, KI, "load '#{path}'; #{SET}"] }
end
FORMS << ["outside: a test's own variable", { "lib/desk.rb" => KT, "test/t.rb" => "class DeskTest\n  def setup = @item = 7\nend\n" }, KS, KI, "false"]

# The advice followed: a right value has to pass, or Ruby says what is wrong.
FORMS << ["own: Card inside Desk", "class Desk\n  class Card\n  end\n  def take(item)\n    raise unless Card === item\n    $seen = item\n  end\nend\n", "class Desk\n  class Card\n  end\n  def take: (Card item) -> untyped\nend\n", I, "(Desk.new.take(7) rescue 0); $seen == 7"]
FORMS << ["followed: ::Card for a nested Card", NEST["::Card"], NSIG["Card"], NI, "(Shop::Desk.new.take(Shop::Card.new); false) rescue $!.is_a?(NameError)"]

FORMS << ["followed: the top Card comes in", "class Card\nend\n" + NEST["::Card"], "class Card\nend\n" + NSIG["Card"], NI, "Shop::Desk.new.take(Card.new); $seen.instance_of?(::Card)"]
FORMS << ["followed: the top Card comes in, full name", "class Card\nend\n" + NEST["::Card"], "class Card\nend\n" + NSIG["::Shop::Card"], NI, "Shop::Desk.new.take(Card.new); $seen.instance_of?(::Card)"]
