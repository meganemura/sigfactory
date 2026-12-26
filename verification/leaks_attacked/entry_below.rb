# frozen_string_literal: true

# Every form of entry_replaced.rb that puts another body in the place of
# `Desk#take`, asked again of `initialize`, and more ways to make a class
# below without a superclass that the text shows, hosts of a module, bodies
# of Ruby's own modules, and files that no check reads.
load File.expand_path("entry_replaced.rb", __dir__)
OLD = FORMS.dup
FORMS.clear
OLD.each do |name, code, signature, subject, wrong|
  next unless subject == I && [N, LOW].include?(wrong) && signature == S && code.include?(T)

  FORMS << ["init: #{name}", code.gsub(":take", ":initialize").gsub("def take", "def initialize").gsub("alias take", "alias initialize").gsub("undef take", "undef initialize").gsub("\"class Desk; def ta\", \"ke(", "\"class Desk; def initia\", \"lize("), IS, II, wrong == N ? IN : IL]
end

LOWS = {
  "const_set, then opened" => "Object.const_set(:Low, Class.new(Desk))\nclass Low\n  BODY\nend\n",
  "const_set by a computed name, then opened" => "Object.const_set([\"L\", \"ow\"].join, Class.new(Desk))\nclass Low\n  BODY\nend\n",
  "two writes at once" => "Low, High = Class.new(Desk), 1\nclass Low\n  BODY\nend\n",
  "made in a def" => "def make(k) = Class.new(k)\nLow = make(Desk)\nclass Low\n  BODY\nend\n",
  "made by then" => "Low = Desk.then { Class.new(_1) }\nclass Low\n  BODY\nend\n",
  "made by send" => "Low = Class.send(:new, Desk)\nclass Low\n  BODY\nend\n",
  "made with ||=" => "Low ||= Class.new(Desk)\nclass Low\n  BODY\nend\n",
  "a local class" => "k = Class.new(Desk)\nk.class_eval { BODY }\nLow = k\n",
  "a local class, opened" => "k = Class.new(Desk)\nLow = k\nclass Low\n  BODY\nend\n",
  "itself" => "class Low < Desk.itself\n  BODY\nend\n",
  "a condition" => "class Low < (ENV[\"NONE\"] ? Object : Desk)\n  BODY\nend\n",
  "a table" => "KINDS = { desk: Desk }\nclass Low < KINDS[:desk]\n  BODY\nend\n",
  "const_get" => "class Low < Object.const_get(:Desk)\n  BODY\nend\n",
  "a call" => "def base = Desk\nclass Low < base\n  BODY\nend\n",
  "a local" => "k = Desk\nclass Low < k\n  BODY\nend\n",
  "a constant of a module" => "module Names\n  Base = Desk\nend\nclass Low < Names::Base\n  BODY\nend\n",
  "an inherited constant" => "class Names\n  Base = Desk\nend\nclass More < Names\n  class Low < Base\n    BODY\n  end\nend\nLow = More::Low\n",
  "an included constant" => "module Names\n  Base = Desk\nend\nclass More\n  include Names\n  class Low < Base\n    BODY\n  end\nend\nLow = More::Low\n",
  "a clone" => "class Mid < Desk\nend\nLow = Mid.clone\nclass Low\n  BODY\nend\n",
  "a second name of the class below" => "class Mid < Desk\nend\nLow = Mid\nclass Low\n  BODY\nend\n",
  "a nested one" => "module Box\n  class Low < ::Desk\n    BODY\n  end\nend\nLow = Box::Low\n",
  "in a def" => "def open_low\n  Object.const_set(:Low, Class.new(Desk) { BODY })\nend\nopen_low\n",
  "in a singleton class" => "class Desk\n  class << self\n    class Under < Desk\n      BODY\n    end\n    def under = Under\n  end\nend\nLow = Desk.under\n",
  "in a list" => "Low = [Desk].map { |k| Class.new(k) { BODY } }.first\n",
  "with inherited and a name" => "class Desk\n  def self.inherited(k)\n    super\n    k.class_eval { BODY }\n  end\nend\nclass Low < Desk\nend\n",
  "in BEGIN" => "class Low < Desk\n  class_exec(1) { |_| BODY }\nend\n"
}
{ "init" => [IT, IBAD, IS, II, IL], "take" => [T, BAD, S, I, LOW], "class" => [CT, "def self.take(item) = $seen = item", CS, CI, CL] }.each do |kind, (code, body, signature, subject, wrong)|
  LOWS.each { |name, text| FORMS << ["#{kind}, below: #{name}", code + text.sub("BODY", body), signature, subject, wrong] unless kind == "class" && text.match?(/\{[^}]*BODY/) }
end

# A module whose host has a body of its own.
[["initialize", "Desk.new(7)", "Low.new(7)"], ["take", "Desk.new.take(7)", "Low.new.take(7)"]].each do |name, call, low|
  tray = "module Tray\n  def #{name}(item)\n    #{G}\n    $seen = item\n  end\nend\n"
  bad = "def #{name}(item) = $seen = item"
  sign = "module Tray\n  def #{name}: (String item) -> #{name == "take" ? "untyped" : "void"}\nend\nclass Desk\n  include Tray\nend\n"
  subject = "item of Tray##{name}"
  { "itself" => ["class Desk\n  include Tray\n  #{bad}\nend\n", call],
    "late" => ["class Desk\n  #{bad}\nend\nDesk.include(Tray)\n", call],
    "below" => ["class Desk\n  include Tray\nend\nclass Low < Desk\n  #{bad}\nend\n", low],
    "below, define_method" => ["class Desk\n  include Tray\nend\nclass Low < Desk\n  define_method(:#{name}) { |item| $seen = item }\nend\n", low],
    "of a module" => ["module Two\n  include Tray\nend\nclass Desk\n  include Two\n  #{bad}\nend\n", call],
    "another module" => ["module Two\n  #{bad}\nend\nclass Desk\n  include Tray\n  include Two\nend\n", call],
    "Class.new" => ["Desk = Class.new { include Tray; #{bad} }\n", call],
    "by send" => ["class Desk\n  #{bad}\nend\nDesk.send(:include, Tray)\n", call],
    "prepend" => ["class Desk\n  prepend Tray\n  #{bad}\nend\nclass Low < Desk\n  #{bad}\nend\n", low] }.each do |how, (text, run)|
    FORMS << ["host #{name}: #{how}", tray + text, sign, subject, GO[run]]
  end
end

# Bodies that Ruby's own modules bring.
has = "class Desk\n  def include?(item)\n    #{G}\n    $seen = item\n  end\n  def each = yield(7)\nend\n"
hs = "class Desk\n  def include?: (String item) -> untyped\n  def each: () { (Integer) -> untyped } -> untyped\nend\n"
hi = "item of Desk#include?"
low = "(Low.new.include?(7) rescue false) == true"
{ "Enumerable below" => "class Low < Desk\n  include Enumerable\nend\n", "Enumerable below, late" => "class Low < Desk\nend\nLow.include(Enumerable)\n",
  "Enumerable below by send" => "class Low < Desk\nend\nLow.send(:include, Enumerable)\n", "Enumerable by Class.new" => "Low = Class.new(Desk) { include Enumerable }\n",
  "Enumerable below by a module" => "module M\n  include Enumerable\nend\nclass Low < Desk\n  include M\nend\n" }.each { |name, text| FORMS << [name, has + text, hs, hi, low] }
FORMS << ["Enumerable prepended", has + "Desk.prepend(Enumerable)\n", hs, hi, "(Desk.new.include?(7) rescue false) == true"]
FORMS << ["Enumerable on one object, in the text", has + "class Other\n  def go = Desk.new.extend(Enumerable).include?(7)\nend\n", hs, hi, "(Other.new.go rescue false) == true"]
FORMS << ["Enumerable on a class below", "class Desk\n  def self.include?(item)\n    #{G}\n    $seen = item\n  end\n  def self.each = yield(7)\nend\nclass Low < Desk\n  extend Enumerable\nend\n", hs.gsub("def ", "def self."), "item of Desk.include?", "(Low.include?(7) rescue false) == true"]
clamp = "class Desk\n  def clamp(item)\n    raise unless Range === item\n    $seen = item\n  end\n  def <=>(_) = 0\nend\n"
FORMS << ["Comparable below", clamp + "class Low < Desk\n  include Comparable\nend\n", "class Desk\n  def clamp: (Range item) -> untyped\nend\n".sub("Range item", "String item"), "item of Desk#clamp", "$seen = nil; Low.new.clamp(1..2); $seen.nil?"]
FORMS.last[1] = FORMS.last[1].sub("Range === item", "String === item")

# Writers that a macro makes below.
wt = "class Desk\n  attr_reader :item\n  def item=(item)\n    #{G}\n    @item = item\n  end\nend\n"
ws = "class Desk\n  def item: () -> untyped\n  def item=: (String item) -> untyped\nend\n"
{ "attr_writer" => "attr_writer :item", "attr_accessor" => "attr_accessor :item", "attr_writer in a list" => "attr_writer(*%i[item])", "attr by send" => "send(:attr_accessor, :item)" }.each do |name, line|
  FORMS << ["writer below: #{name}", wt + "class Low < Desk\n  #{line}\nend\n", ws, "item of Desk#item=", "k = Low.new; (k.item = 7) rescue 0; k.item == 7"]
end

# The other body stands in a file that is not lib/desk.rb.
{ "init" => [IT, IBAD, IS, II, IL], "take" => [T, BAD, S, I, LOW] }.each do |kind, (code, body, signature, subject, wrong)|
  text = "class Low < Desk\n  #{body}\nend\n"
  %w[lib/desk/low.rb test/low_test.rb spec/low_spec.rb bin/low exe/low Rakefile tasks/low.rake config/low.ru script/low.rb low.gemspec.rb .low.rb].each do |path|
    FORMS << ["#{kind}, file #{path}", { "lib/desk.rb" => code, path => (path.match?(/bin|exe/) ? "#!/usr/bin/env ruby\n" : "") + text }, signature, subject, "load '#{path}'; #{wrong}"]
  end
  FORMS << ["#{kind}, file reopens", { "lib/desk.rb" => code, "bin/low" => "#!/usr/bin/env ruby\nclass Desk\n  #{body}\nend\n" }, signature, subject, "load 'bin/low'; #{kind == "init" ? IN : N}"]
  FORMS << ["#{kind}, file made by eval", { "lib/desk.rb" => code, "bin/low" => "#!/usr/bin/env ruby\nk = Class.new(Desk)\nk.class_eval { #{body} }\nLow = k\n" }, signature, subject, "load 'bin/low'; #{wrong}"]
end

# What the check itself says.
FORMS << ["Card in the singleton class", "class Card\nend\nclass Desk\n  class << self\n    def take(item)\n      raise unless Card === item\n      $seen = Card.equal?(::Card) ? 0 : 7\n    end\n  end\nend\nclass << Desk\n  class Card\n  end\nend\n", "class Card\nend\nclass Desk\n  def self.take: (Card item) -> untyped\nend\n", CI, "Desk.take(Desk.singleton_class::Card.new); $seen == 7"]
FORMS << ["Card by a path", "module Box\n  class Card\n  end\nend\nclass Tin\n  include Box\nend\nclass Desk\n  def take(item)\n    raise unless Tin::Card === item\n    $seen = Tin::Card.equal?(Box::Card) ? 0 : 7\n  end\nend\nOther = Tin\nclass Other::Card\nend\n", "module Box\n  class Card\n  end\nend\nclass Tin\n  include Box\nend\nclass Desk\n  def take: (Box::Card item) -> untyped\nend\n", I, "Desk.new.take(Tin::Card.new); $seen == 7"]
FORMS << ["raise of a delegated thread", "require \"delegate\"\nclass Desk < SimpleDelegator\n  def take(item)\n    raise unless String === item\n    $seen = item\n  end\nend\n", "class Desk < SimpleDelegator\n  def take: (String item) -> untyped\nend\n", I, "t = Thread.new {}; t.join; Desk.new(t).take(7) rescue 0; $seen == 7"]
FORMS << ["Desk is a Thread", "class Desk < Thread\n  def take(item)\n    raise unless String === item\n    $seen = item\n  end\nend\n", "class Desk < Thread\n  def take: (String item) -> untyped\nend\n", I, "t = Desk.new {}; t.join; t.take(7) rescue 0; $seen == 7"]
