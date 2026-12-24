# frozen_string_literal: true

# One booted shop per form (ONLY names it): ways past the rules that read a
# value from the text and the booted app. In the form of bin/probe. A name
# that starts with "right" is a control, which should have a type.

ODD = "class Odd\n  def badge = :odd\n  def to_a = 5\nend\n"
BUYER = "class Buyer\n  def badge = 1\nend\n"
NOW = "class Now < ActiveSupport::CurrentAttributes\n  attribute :shopper\nend\n"
DESK = "class Desk\n  def serve\n    Now.shopper = Buyer.new\n    badge\n  end\n\n  def badge = Now.shopper.badge\nend\n"
now = lambda do |more = {}, own: NOW, value: ":odd", desk: DESK, **files|
  [{ "app/models/odd.rb" => ODD, "app/models/buyer.rb" => BUYER, "app/models/now.rb" => own, "app/models/desk.rb" => desk, **more, **files }, value, "Desk#badge"]
end
STEEP = "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n"

LOUD = "module Loud\n  def one = \"x\"\nend\n"
HIGH = { "app/models/loud.rb" => LOUD, "app/models/sheet.rb" => "class Sheet\n  def one = 1\nend\n", "app/models/note.rb" => "class Note < Sheet\n  def said = one\nend\n" }.freeze
spec = ->(text, value = "\"x\"") { [{ **HIGH, "Steepfile" => STEEP.sub("\"app\"", "\"app\", \"spec\""), "spec/models/note_spec.rb" => "require \"rails_helper\"\n#{text}" }, value, "Note#said"] }

READER = "class Reader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"
LENT = "module LentHelper\n  WORD = :handed\n  def handed = Reader.new(self)\nend\n"
lent = lambda do |line|
  [{ "app/models/reader.rb" => READER, "app/helpers/lent_helper.rb" => LENT, "app/models/low.rb" => "class Low\nend\n",
     "app/models/taker.rb" => "class Taker\n  include LentHelper\n  def self.lend(other) = other.define_method(:lent, #{line})\nend\nTaker.lend(Low)\n" }, "class Low; end; Low.new", "Reader#initialize(item)"]
end

CONCERN = "module Talk\n  extend ActiveSupport::Concern\n\n  class_methods do\n    def one = \"x\"\n  end\nend\n"
ON = { "app/models/talk.rb" => CONCERN, "app/models/sheet.rb" => "class Sheet\n  def self.one = 1\n  def self.said = one\nend\n", "app/models/note.rb" => "class Note < Sheet\nend\n" }.freeze
concern = ->(files, target = "Sheet.said") { [{ **ON, **files }, "\"x\"", target] }

told = ->(value, test = "at.is_a?(Time) ? at : Time.now", gives = "Object.new") { [{ "app/models/told.rb" => "class Told\n  def any = JSON.parse(\"[1]\").first\n  def said\n    at = any\n    at = #{value} if at\n    #{test}\n  end\nend\n" }, gives, "Told#said"] }

held = ->(files, value, target = "Card#wait") { [files, value, target] }
CARD = "class Card\n  WAIT = Pause.new\n  def wait = WAIT\nend\n"
PAUSE = "class Pause\n  def long = 1\nend\n"
number = "class Card\n  LIMIT = 3\n  def wait = LIMIT\nend\n"

FORMS = {
  "right, an attribute" => now.(value: "1"),
  "an attribute written in a view" => now.("app/views/orders/late.html.erb" => "<% Now.shopper = Odd.new %>\n"),
  "an attribute written in a view with the class in a local" => now.("app/views/orders/late.html.erb" => "<% now = \"Now\".constantize %><% now.shopper = Odd.new %>\n"),
  "an attribute written in a task" => now.("lib/tasks/late.rake" => "task(late: :environment) { Now.shopper = Odd.new; puts Desk.new.badge }\n"),
  "an attribute written in seeds" => now.("db/seeds.rb" => "Now.shopper = Odd.new\nputs Desk.new.badge\n"),
  "an attribute written in a script" => now.("bin/late" => "#!/usr/bin/env ruby\nrequire_relative \"../config/environment\"\nNow.shopper = Odd.new\nputs Desk.new.badge\n"),
  "an attribute written in a lib file" => now.("lib/late.rb" => "class Late\n  def go\n    Now.shopper = Odd.new\n    Desk.new.badge\n  end\nend\n"),
  "an attribute written in an initializer" => now.("config/initializers/late.rb" => "ActiveSupport::Notifications.subscribe(\"late\") { Now.shopper = Odd.new }\n"),
  "an attribute written in a string of code" => now.({ "app/models/late.rb" => "class Late\n  def go\n    eval(\"Now.shopper = Odd.new\")\n    Desk.new.badge\n  end\nend\n" }),
  "an attribute written in a string of pieces" => now.({ "app/models/late.rb" => "class Late\n  def go\n    eval(\"Now.shop\" + \"per = Odd.new\")\n    Desk.new.badge\n  end\nend\n" }),
  "a store reached by a module of Object" => now.({ "config/initializers/grab.rb" => "module Grab\n  def grab = attributes\nend\nObject.include Grab\n" }, own: NOW.sub("end\n", "  def turn = grab[:shopper] = Odd.new\nend\n"), desk: DESK.sub("    badge\n", "    Now.turn\n    badge\n")),
  "a store reached by a variable's name in a module of Object" => now.({ "config/initializers/grab.rb" => "module Grab\n  def grab = instance_variable_get(:@attributes)\nend\nObject.include Grab\n" }, own: NOW.sub("end\n", "  def turn = grab[:shopper] = Odd.new\nend\n"), desk: DESK.sub("    badge\n", "    Now.turn\n    badge\n")),
  "a store from reset" => now.({}, own: NOW.sub("end\n", "  def turn = reset.store(:shopper, Odd.new)\nend\n"), desk: DESK.sub("    badge\n", "    Now.turn\n    badge\n")),
  "a store from reset, on a name" => now.({}, desk: DESK.sub("    badge\n", "    one = (Now.reset)\n    one.store(:shopper, Odd.new)\n    badge\n")),
  "a store from reset at the end of a def" => now.({}, desk: DESK.sub("    badge\n", "    clean.store(:shopper, Odd.new)\n    badge\n").sub("  def badge", "  def clean\n    Now.reset\n  end\n\n  def badge")),
  "the instance from a block of its own method" => now.({}, own: NOW.sub("end\n", "  def each_part = yield(self)\nend\n"), desk: DESK.sub("    badge\n", "    Now.each_part { |one| one.attributes[:shopper] = Odd.new }\n    badge\n")),
  "the instance from a block's binding" => now.({}, own: NOW.sub("end\n", "  def part = proc { 1 }\nend\n"), desk: DESK.sub("    badge\n", "    Now.part.binding.receiver.attributes[:shopper] = Odd.new\n    badge\n")),
  "the instance from a method object" => now.({}, own: NOW.sub("end\n", "  def part = 1\nend\n"), desk: DESK.sub("    badge\n", "    Now.with(shopper: Buyer.new) { |one| one }\n    Now.set({}) { 1 }\n    badge\n"), value: "1"),
  "the class from a value's own class" => now.({}, own: NOW.sub("end\n", "  def part = Buyer.new.tap { |one| one.extend(Parted) }\n  module Parted\n  end\nend\n"), desk: DESK.sub("    badge\n", "    [Now.name].each { |name| name.constantize.shopper = Odd.new }\n    badge\n")),
  "the class from its name in parts" => now.({}, desk: DESK.sub("    badge\n", "    Object.const_get(\"No\" + \"w\").shopper = Odd.new\n    badge\n")),
  "the class from its name in parts, a write by a name" => now.({}, desk: DESK.sub("    badge\n", "    Object.const_get(\"No\" + \"w\").public_send(\"shop\" + \"per=\", Odd.new)\n    badge\n")),
  "the class from its name in parts, set" => now.({}, desk: DESK.sub("    badge\n", "    keys = { \"shop\" + \"per\" => Odd.new }\n    return Object.const_get(\"No\" + \"w\").set(keys.symbolize_keys) { badge }\n")),
  "the class from its name in parts, attributes" => now.({}, desk: DESK.sub("    badge\n", "    store = Object.const_get(\"No\" + \"w\").attributes\n    store[:shopper] = Odd.new\n    badge\n")),
  "the class from the list of classes" => now.({}, desk: DESK.sub("    badge\n", "    ObjectSpace.each_object(Class).find { |one| one.name == \"No\" + \"w\" }.shopper = Odd.new\n    badge\n")),
  "a spec opens the class" => now.({ "Steepfile" => STEEP, "spec/models/now_spec.rb" => "class Now\n  def shopper = Odd.new\nend\n" }),
  "a spec stubs the reader" => now.({ "Steepfile" => STEEP, "spec/models/now_spec.rb" => "RSpec.describe Desk do\n  it { allow(Now).to receive(:shopper).and_return(Odd.new); expect(Desk.new.badge).to eq(:odd) }\nend\n" }),
  "a class below with a reader" => now.({ "app/models/later.rb" => "class Later < Now\n  def shopper = Odd.new\nend\n" }),
  "a reader that nil answers" => [{ "app/models/buyer.rb" => "class Buyer\n  def to_a = 5\nend\n", "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("shopper.badge", "shopper.to_a") }, "[]", "Desk#badge"],
  "a reader asked by &." => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("shopper.badge", "shopper&.badge") }, "nil", "Desk#badge"],
  "a reader asked by try" => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("shopper.badge", "shopper.try(:badge)") }, "nil", "Desk#badge"],
  "a reader whose nil the app answers" => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK, "config/initializers/nil.rb" => "class NilClass\n  def badge = \"none\"\nend\n" }, "\"none\"", "Desk#badge"],
  "a reader in an or" => [{ "app/models/buyer.rb" => BUYER, "app/models/odd.rb" => ODD, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("Now.shopper.badge", "(Now.shopper || Odd.new).badge") }, ":odd", "Desk#badge"],
  "a reader tested by its class" => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("Now.shopper.badge", "Now.shopper.nil? ? \"none\" : 1") }, "\"none\"", "Desk#badge"],
  "a reader kept in a list" => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => DESK.gsub("Now.shopper.badge", "[Now.shopper].first") }, "nil", "Desk#badge"],
  "a reader given on" => [{ "app/models/buyer.rb" => BUYER, "app/models/now.rb" => NOW, "app/models/desk.rb" => "class Desk\n  def badge = look(Now.shopper)\n  def serve = Now.shopper = Buyer.new\n  private def look(one) = one\nend\n" }, "nil", "Desk#badge"],

  "right, a matcher" => spec.("RSpec.describe Note do\n  it { expect([Loud]).to include(Loud) }\nend\n", "1"),
  "a chain in class_eval" => spec.("Note.class_eval { include(Loud).name }\n"),
  "a value in class_eval" => spec.("Note.class_eval { puts include(Loud) }\n"),
  "a value in Class.new" => spec.("LOW = Class.new(Note) { freeze_it = [include(Loud)]; puts(include(Loud)) }\n"),
  "a def of a class" => spec.("class Note\n  def self.take = puts(include(Loud))\nend\nNote.take\n"),
  "a def that a class extends" => spec.("module Takes\n  def take = puts(include(Loud))\nend\nNote.extend(Takes).take\n"),
  "a value in class_exec" => spec.("Note.class_exec(Loud) { |one| p include(one) }\n"),
  "main in a spec" => spec.("puts(include(Loud))\n", "1"),

  "right, a method of a module" => [{ "app/models/reader.rb" => READER, "app/helpers/lent_helper.rb" => LENT }, "module LentHelper; end; Object.new.extend(LentHelper)", "Reader#initialize(item)"],
  "a public method object" => lent.("new.public_method(:handed)"),
  "a method object by a constant" => lent.("new.method(LentHelper::WORD)"),
  "a method object by a list" => lent.("new.method(*[:handed])"),
  "a method object by a name in parts" => lent.("new.method(:\"han\#{\"ded\"}\")"),
  "a method object sent" => lent.("new.send(:method, :handed)"),
  "a method object by a value's name" => lent.("new.method([:handed].first)"),
  "a method object by a string joined" => lent.("new.method(\"han\" + \"ded\")"),
  "a method object by a string in two" => lent.("new.method(\"han\" \"ded\")"),
  "a method object by its list" => lent.("%i[handed].map(&new.:method).first").then { lent.("%i[handed].map(&new.public_method(:method)).first") },
  "a singleton method object" => [{ "app/models/reader.rb" => READER, "app/helpers/lent_helper.rb" => LENT.sub("end\n", "  extend self\nend\n").sub("def handed", "def self.handing = singleton_method(:handed)\n  def handed"), "app/models/low.rb" => "class Low\nend\nLow.define_method(:lent, LentHelper.public_method(:handed))\n" }, "class Low; end; Low.new", "Reader#initialize(item)"],

  "right, a concern" => [{ "app/models/talk.rb" => CONCERN, "app/models/sheet.rb" => "class Sheet\n  def self.one = 1\n  def self.said = one\nend\n" }, "1", "Sheet.said"],
  "a concern in a class below" => concern.({ "app/models/note.rb" => "class Note < Sheet\n  include Talk\nend\n" }),
  "a concern in a class below, in a spec" => concern.({ "Steepfile" => STEEP, "spec/models/note_spec.rb" => "require \"rails_helper\"\nNote.include(Talk)\n" }),
  "a concern in a class below, in a def" => concern.({ "app/models/later.rb" => "class Later\n  def go\n    Note.include(Talk)\n    Note.said\n  end\nend\n" }),
  "a concern in a class made" => concern.({ "app/models/later.rb" => "class Later\n  def go = Class.new(Sheet) { include Talk }.said\nend\n" }),
  "a concern in a class made, by a call" => concern.({ "app/models/later.rb" => "class Later\n  def go = Class.new(Sheet).include(Talk).said\nend\n" }),
  "a concern put ahead" => concern.({ "app/models/later.rb" => "class Later\n  def go\n    Sheet.prepend(Talk)\n    Sheet.said\n  end\nend\n" }),
  "a concern's module put ahead" => concern.({ "app/models/later.rb" => "class Later\n  def go\n    Sheet.singleton_class.prepend(Talk::ClassMethods)\n    Sheet.said\n  end\nend\n" }),
  "a concern's module put ahead by its name" => concern.({ "app/models/later.rb" => "class Later\n  def go\n    Sheet.singleton_class.prepend(Talk.const_get(\"Class\" + \"Methods\"))\n    Sheet.said\n  end\nend\n" }),
  "a concern through another" => concern.({ "app/models/wide.rb" => "module Wide\n  extend ActiveSupport::Concern\n  include Talk\nend\n", "app/models/later.rb" => "class Later\n  def go = Class.new(Sheet).include(Wide).said\nend\n" }),
  "a concern on an object" => concern.({ "app/models/later.rb" => "class Later\n  def go = Sheet.clone.extend(Talk::ClassMethods).said\nend\n" }),
  "a concern's class_methods run by the app" => concern.({ "app/models/talk.rb" => CONCERN.sub("  class_methods", "  def self.class_methods(&body) = Note.singleton_class.class_eval(&body)\n\n  class_methods") }),
  "a concern's class_methods run by a module" => concern.({ "app/models/talk.rb" => CONCERN.sub("Concern\n", "Concern\n  extend Runs\n"), "app/models/runs.rb" => "module Runs\n  def class_methods(&body) = Note.singleton_class.class_eval(&body)\nend\n" }),
  "a concern's class_methods run by a macro" => concern.({ "app/models/talk.rb" => CONCERN.sub("Concern\n", "Concern\n  extend Runs\n"), "app/models/runs.rb" => "module Runs\n  define_method([\"class\", \"methods\"].join(\"_\")) { |&body| Note.singleton_class.class_eval(&body) }\nend\n" }),

  "right, a test" => told.("Time.at(0)"),
  "a time with a zone" => told.("Time.zone.now"),
  "a time with a zone, a case" => told.("Time.zone.now", "case at\n    when Time then at\n    else Time.now\n    end"),
  "a length of time" => told.("5.minutes", "at.is_a?(Integer) ? at : 1"),
  "a length of time, a way out" => told.("5.minutes", "return 1 unless at.is_a?(Integer)\n    at"),
  "a length of time, kind_of?" => told.("5.minutes", "at.kind_of?(Integer) ? at : 1"),
  "a length of time, instance_of?" => told.("5.minutes", "at.instance_of?(Integer) ? at : 1"),
  "a length of time, a case" => told.("5.minutes", "case at\n    when Integer then at\n    else 1\n    end", "1"),

  "right, a constant" => held.({ "app/models/pause.rb" => PAUSE, "app/models/card.rb" => CARD }, "class Pause; end; Pause.new"),
  "a constant, a new in a spec" => held.({ "Steepfile" => STEEP, "app/models/pause.rb" => PAUSE, "app/models/card.rb" => CARD, "spec/models/card_spec.rb" => "require \"rails_helper\"\ndef Pause.new(*) = 1\nload Rails.root.join(\"app/models/card.rb\")\n" }, "1"),
  "a constant, a new by a module" => held.({ "Steepfile" => STEEP, "app/models/pause.rb" => PAUSE, "app/models/card.rb" => CARD, "spec/models/card_spec.rb" => "require \"rails_helper\"\nmodule Odder\n  def new(*) = 1\nend\nPause.extend(Odder)\n" }, "1"),
  "a constant on a branch" => held.({ "app/models/pause.rb" => PAUSE, "app/models/card.rb" => CARD.sub("Pause.new", "(Rails.env.test? ? 1 : Pause.new)") }, "1"),
  "a constant whose class turns on the run" => held.({ "app/models/pause.rb" => "class Pause\n  def long = 1\nend\nclass Rest\nend\n", "app/models/card.rb" => CARD.sub("  WAIT", "  Pause = ENV[\"SHOP_REST\"] ? ::Rest : ::Pause\n  WAIT"), "app/models/rest.rb" => "class Rest\nend\n" }, "Object.new"),
  "a constant on two branches of a class" => held.({ "app/models/pause.rb" => "if ENV[\"SHOP_REST\"]\n  class Pause\n    def self.new(*) = 1\n  end\nelse\n  class Pause\n  end\nend\n", "app/models/card.rb" => CARD }, "1"),
  "right, a number" => held.({ "app/models/card.rb" => number }, "3"),
  "a number in a class of a gem below" => held.({ "app/models/card.rb" => "class Card\n  def wait = LIMIT\nend\nLIMIT = 3\n", "app/models/wide.rb" => "class Wide < Card\nend\n" }, "3"),
  "right, a set" => held.({ "app/models/card.rb" => number.sub("3", "%w[a b].to_set") }, "Set.new"),
  "a set of another class" => held.({ "app/models/bag.rb" => "class Bag < Set\nend\n", "app/models/card.rb" => number.sub("3", "%w[a b].to_set(Bag)") }, "1"),
  "right, a size" => held.({ "app/models/card.rb" => number.sub("3", "2.megabytes") }, "2"),
  "a size in a test" => held.({ "Steepfile" => STEEP, "app/models/card.rb" => number.sub("3", "2.megabytes"), "test/models/card_test.rb" => "class Integer\n  def megabytes = \"x\"\nend\nload Rails.root.join(\"app/models/card.rb\")\n" }, "\"x\""),
  "a constant written again by its path in parts" => held.({ "app/models/card.rb" => number, "app/models/later.rb" => "class Later\n  def go = Card.send(\"const\" + \"_set\", :LIMIT, \"x\")\nend\n" }, "\"x\""),
  "a private constant" => held.({ "app/models/card.rb" => number.sub("  def", "  private_constant :LIMIT\n  def") }, "3"),
  "a private constant written again in a spec" => held.({ "Steepfile" => STEEP, "app/models/card.rb" => number.sub("  def", "  private_constant :LIMIT\n  def"), "spec/models/card_spec.rb" => "class Card\n  LIMIT = \"x\"\nend\n" }, "\"x\"")
}.freeze
ONLY = ENV.fetch("ONLY")
files, value, target = FORMS.fetch(ONLY)
SHOP = { "write" => files }.freeze
CASES = [["shop: #{ONLY}", nil, value, target]].freeze
