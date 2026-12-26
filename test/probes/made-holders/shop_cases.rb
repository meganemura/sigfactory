# frozen_string_literal: true

# A class made from nothing holds a helper of the app, and its own def
# answers the call that the helper makes on self. ONLY picks one form, since
# one that may reach any module hides the rest.
OWN = "def content_tag(*) = 7"
FORMS = {
  "control" => ["Pin = Struct.new(:a) do\n  #{OWN}\nend", "11"],
  "an include" => ["Pin = Class.new do\n  include MoneyHelper\n  #{OWN}\nend", "Pin.new.note"],
  "an include in a def" => ["class Pin\n  def self.show\n    kind = Class.new do\n      include MoneyHelper\n      #{OWN}\n    end\n    kind.new.note\n  end\nend", "Pin.show"],
  "a later include" => ["class Pin\n  def self.show\n    kind = Class.new do\n      #{OWN}\n    end\n    kind.include(MoneyHelper)\n    kind.new.note\n  end\nend", "Pin.show"],
  "an extend" => ["class Pin\n  def self.show\n    kind = Class.new do\n      #{OWN}\n    end\n    kind.new.extend(MoneyHelper).note\n  end\nend", "Pin.show"],
  "a struct opened again" => ["Pin = Struct.new(:a) do\n  #{OWN}\nend\nclass Pin\n  include MoneyHelper\nend", "Pin.new(1).note"],
  "a class below" => ["class Pin < Struct.new(:a) { #{OWN} }\n  include MoneyHelper\nend", "Pin.new(1).note"],
  "two classes below" => ["Top = Struct.new(:a) do\n  #{OWN}\nend\nclass Mid < Top\nend\nclass Pin < Mid\n  include MoneyHelper\nend", "Pin.new(1).note"],
  "a data" => ["Pin = Data.define(:a) do\n  include MoneyHelper\n  #{OWN}\nend", "Pin.new(a: 1).note"],
  "a class below by Class.new" => ["Top = Struct.new(:a) do\n  #{OWN}\nend\nPin = Class.new(Top) { include MoneyHelper }", "Pin.new(1).note"]
}.freeze
name = FORMS.keys.grep(Regexp.new(ENV["ONLY"] || "\\Aan include\\z")).first
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "app/helpers/money_helper.rb" => "module MoneyHelper\n  def note = content_tag(:p, \"Paid\")#{".length" if name == "control"}\nend\n",
               "app/models/pin.rb" => "#{FORMS.fetch(name).first}\n" }
}.freeze
CASES = [["a made class, #{name}", nil, FORMS.fetch(name).last, "MoneyHelper#note"]].freeze
