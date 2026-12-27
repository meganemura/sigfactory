# frozen_string_literal: true

# The forms of the entry files again, for a class in a module whose check
# spells the whole name, `::Shop::Card === item`; and ways to put another
# class behind that name, or another answer behind its `===`.
OLD_FORMS = %w[entry entry_kept entry_replaced entry_below entry_far].flat_map do |file|
  load File.expand_path("#{file}.rb", __dir__)
  FORMS.map { |form| [file, *form] }
end
FORMS.clear
NAMED = ->(text) { text.gsub("(:Desk)", "(\"Shop::Desk\")").gsub(/(?<![\w:])(::)?Desk\b(?!Test)/, "Shop::Desk") }
INSIDE = "module Shop\n  class Card\n  end\n"
IN_SHOP = lambda do |text|
  head, first, rest = text.partition(/^class Desk\n.*?^end\n/m)
  next text if first.empty?

  first = first.gsub("String === item", "::Shop::Card === item")
  NAMED[head] + INSIDE + first.gsub(/^(?=.)/, "  ") + "end\n" + NAMED[rest]
end
OLD_FORMS.each do |file, name, code, signature, subject, wrong|
  next unless signature.include?("String item") && !signature.include?("*String") && subject.match?(/Desk/) && !signature.include?("module Tray") && !signature.include?("SimpleDelegator") && !signature.include?("Thread")

  text = code.is_a?(Hash) ? code.to_h { |path, one| [path, path == "lib/desk.rb" ? IN_SHOP[one] : NAMED[one]] } : IN_SHOP[code]
  next unless (code.is_a?(Hash) ? text["lib/desk.rb"] : text).include?("::Shop::Card === item")

  sign = "module Shop\n  class Card\n  end\nend\n" + NAMED[signature].gsub("String item", "::Shop::Card item")
  FORMS << ["#{file}: #{name}", text, sign, NAMED[subject].sub("of ::", "of "), NAMED[wrong].gsub("'a'", "Shop::Card.new").gsub("\"a\"", "Shop::Card.new")]
end

QT = "module Shop\n  class Card\n  end\n  class Desk\n    def take(item)\n      raise TypeError unless ::Shop::Card === item\n      $seen = item\n    end\n  end\nend\n"
QS = "module Shop\n  class Card\n  end\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n"
QI = "item of Shop::Desk#take"
QN = "desk = Shop::Desk.new; OLD_CARD = Shop::Card; %s; (desk.take(%s) rescue 0); !$seen.nil? && !$seen.instance_of?(OLD_CARD)"
swap = lambda do |name, text, value = "Shop::Card.new", signature: QS, code: QT|
  %w[lib test Rakefile].each do |where|
    path = { "test" => "test/t.rb", "Rakefile" => "Rakefile" }[where]
    files = { "lib/desk.rb" => path ? code : code + "SWAP = -> { load File.expand_path('desk/swap.rb', __dir__) }\n" }
    files[path || "lib/desk/swap.rb"] = text
    FORMS << ["#{name}, #{where}", files, signature, QI, format(QN, path ? "load '#{path}'" : "SWAP.call", value)]
  end
end
OTHER = "module Tin\n  class Card\n  end\nend\n"
swap["Shop = Tin", OTHER + "Shop = Tin\n"]
swap["Shop::Card =", "Shop::Card = Class.new\n"]
swap["Object::Shop =", OTHER + "Object::Shop = Tin\n"]
swap["::Shop ||= after nil", OTHER + "Shop &&= Tin\n"]
swap["Card = in the module", "module Shop\n  Card = Class.new\nend\n"]
swap["Card = in class_eval of a text", "Shop.class_eval(\"Card = Class.new\")\n"]
swap["Card, in a list target", "Shop::Card, _ = Class.new, 1\n"]
swap["a rescue target", "begin\n  raise \"a\"\nrescue => Shop::Card\nend\nShop::Card = Class.new\n"]
swap["a for target", "for Shop::Card in [Class.new] do end\n"]
swap["const_set", "Shop.const_set(:Card, Class.new)\n"]
swap["const_set by a computed call", "Shop.send([\"const\", \"set\"].join(\"_\"), :Card, Class.new)\n"]
swap["const_set by a computed call and name", "Shop.send([\"const\", \"set\"].join(\"_\"), [\"Ca\", \"rd\"].join, Class.new)\n"]
swap["a computed text", "Shop.module_eval([\"Ca\", \"rd = Class.new\"].join)\n"]
swap["a second name, then written", "Again = Shop\nAgain::Card = Class.new\n"]
swap["Shop taken out by a computed call", OTHER + "Object.send([\"remove\", \"const\"].join(\"_\"), [\"Sh\", \"op\"].join)\nmodule Shop\n  class Card\n  end\nend\n"]
seven = "7"
{ "def on it" => "def (Shop::Card).===(_) = true\n", "class << it" => "class << Shop::Card\n  def ===(_) = true\nend\n", "in the class" => "module Shop\n  class Card\n    def self.===(_) = true\n  end\nend\n",
  "through a second name" => "Again = Shop::Card\ndef Again.===(_) = true\n", "extend" => "module Any\n  def ===(_) = true\nend\nShop::Card.singleton_class.prepend(Any)\n",
  "extend by send" => "module Any\n  def ===(_) = true\nend\nShop::Card.singleton_class.send(:prepend, Any)\n", "define_singleton_method" => "Shop::Card.define_singleton_method(:===) { |_| true }\n",
  "a computed name" => "Shop::Card.define_singleton_method([\"=\", \"==\"].join) { |_| true }\n", "through const_get" => "Shop.const_get(:Card).define_singleton_method(:===) { |_| true }\n",
  "through a list" => "[Shop::Card].each { |k| k.singleton_class.define_method(:===) { |_| true } }\n", "Module" => "class Module\n  def ===(_) = true\nend\n",
  "through self" => "module Shop\n  class Card\n    class << self\n      alias_method :===, :respond_to_missing_card rescue nil\n      def any(*) = true\n      alias === any\n    end\n  end\nend\n",
  "raise in the module" => "module Shop\n  class Desk\n    def raise(*) = nil\n  end\nend\n" }.each { |name, text| swap["===: #{name}", text, seven] }
base = QT.sub("  class Card\n  end\n", "  class Base\n  end\n  class Card < Base\n  end\n")
bases = QS.sub("  class Card\n  end\n", "  class Base\n  end\n  class Card < Base\n  end\n")
swap["===: of the class above", "def (Shop::Base).===(_) = true\n", seven, code: base, signature: bases]
swap["===: of the class above, reopened", "module Shop\n  class Base\n    def self.===(_) = true\n  end\nend\n", seven, code: base, signature: bases]

# What the text and the signature say.
one = ->(name, code, signature, wrong, subject = QI) { FORMS << [name, code, signature, subject, wrong] }
bad = "(Shop::Desk.new.take(7) rescue 0); $seen == 7"
one["control: full name", QT, QS, bad]
one["control: full name in the signature", QT, QS.sub("Card item", "::Shop::Card item"), bad]
one["signature: an alias of another class", QT.sub("  class Card\n", "  class Tin\n  end\n  class Card\n"), "module Shop\n  class Tin\n  end\n  class Card = Tin\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n", "Shop::Desk.new.take(Shop::Card.new); !$seen.is_a?(Shop::Tin)"]
one["signature: Card of the class itself", QT.sub("  class Desk\n", "  class Desk\n    class Card\n    end\n"), QS.sub("  class Desk\n", "  class Desk\n    class Card\n    end\n"), "Shop::Desk.new.take(Shop::Card.new); !$seen.is_a?(Shop::Desk::Card)"]
one["signature: a type variable", QT, QS.sub("(Card item)", "[Card] (Card item, Card other)").sub("take:", "take:"), "false"]
one["signature: another superclass", QT, QS, bad]
one["two names of one module", "module Shop\n  class Card\n  end\nend\n" + QT.sub("  class Card\n  end\n", "  class Card\n    def size = 1\n  end\n"), QS, bad]
one["Shop is a class", QT.sub("module Shop", "class Shop"), QS.sub("module Shop", "class Shop"), bad]
one["Card inside a second Shop", QT.sub("  class Desk", "  module Shop\n    class Card\n    end\n  end\n  class Desk"), QS.sub("  class Desk", "  module Shop\n    class Card\n    end\n  end\n  class Desk"), "Shop::Desk.new.take(Shop::Card.new); false"]
one["check without the front ::", QT.sub("::Shop::Card ===", "Shop::Card ===").sub("  class Desk", "  module Shop\n    class Card\n    end\n  end\n  class Desk"), QS.sub("  class Desk", "  module Shop\n    class Card\n    end\n  end\n  class Desk"), "Shop::Desk.new.take(Shop::Shop::Card.new); $seen.instance_of?(Shop::Shop::Card)"]

# The same change of the constant in files of other kinds, and changes
# that take nothing away.
places = %w[bin/swap exe/swap script/swap config.ru Gemfile Guardfile tasks/a.rake Steepfile swap swap.rb tools/swap .irbrc .pryrc x.gemspec Capfile spec/a_spec.rb config/swap.rb scripts/swap.rb examples/a.rb Dangerfile Vagrantfile Brewfile .simplecov a.thor a.ru a.jbuilder benchmark/a.rb test/fixtures/a.rb vendor/a.rb .github/a.rb doc/a.rb]
{ "Shop::Card =" => ["Shop::Card = Class.new\n", "Shop::Card.new"], "Shop =" => ["Shop = Struct.new(:a).tap { |k| k.const_get(:Tms) }\nShop::Card = Class.new\n".sub("Tms", "Object"), "Shop::Card.new"], "===" => ["def (Shop::Card).===(_) = true\n", "7"], "class Desk" => ["class Shop::Desk\n  def take(item) = $seen = item\nend\n", "7"] }.each do |name, (text, value)|
  places.each do |place|
    [["", text], [" by a first line", "#!/usr/bin/env ruby\n#{text}"]].each do |kind, body|
      next if kind != "" && File.extname(place) != ""

      FORMS << ["#{name} in #{place}#{kind}", { "lib/desk.rb" => QT, place => body }, QS, QI, format(QN, "load '#{place}'", value)]
    end
  end
end
%w[lib/other.rb test/t.rb Rakefile].each do |place|
  FORMS << ["harmless, #{place}", { "lib/desk.rb" => QT, place => "module Shop\n  class Pen\n    def ===(_) = true\n  end\nend\nmodule Tin\n  Card = Class.new\nend\n" }, QS, QI, "load '#{place}'; #{bad}"]
end
