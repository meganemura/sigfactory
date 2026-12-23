# frozen_string_literal: true

# A parameter takes the type of a default that is no literal (DefaultValues).
# DV1 to DV3 are the controls, which keep a type with
# SIGFACTORY_CLOSED_WORLD=1. In the others the expression gives something
# else on some object, by one more way. An expression runs without the app,
# so it writes the value that the app gives.
FORMS = {
  "Plain" => ["def keep(item = pick_plain) = item\n  def pick_plain = 1", "PlainBox.new.keep"],
  "Named" => ["def keep(item: Time.now) = item", "NamedBox.new.keep"],
  "Shared" => ["def self.keep(item = pick_shared) = item\n  def self.pick_shared = 1", "SharedBox.keep"],
  "Below" => ["def keep(item = pick_below) = item\n  def pick_below = 1", "LowBox.new.keep", "class LowBox < BelowBox\n  def pick_below = \"x\"\nend"],
  "Lone" => ["def keep(item = pick_lone) = item\n  def pick_lone = 1", "box = LoneBox.new\n    def box.pick_lone = \"x\"\n    box.keep"],
  "Made" => ["def keep(item = pick_made) = item\n  def pick_made = 1", "MadeBox.define_method(:pick_made) { \"x\" }\n    MadeBox.new.keep"],
  "Ahead" => ["prepend AheadPick\n  def keep(item = pick_ahead) = item\n  def pick_ahead = 1", "AheadBox.new.keep", "module AheadPick\n  def pick_ahead = \"x\"\nend"],
  "Late" => ["LATE = 1\n  def keep(item = LATE) = item", "LateBox.send(:remove_const, :LATE)\n    LateBox.const_set(:LATE, \"x\")\n    LateBox.new.keep"],
  "Empty" => ["attr_writer :size\n  def keep(item = @size) = item", "box = EmptyBox.new\n    box.size = 1\n    EmptyBox.new.keep"],
  "Twice" => ["def keep(item = pick_twice) = item\n  def pick_twice = 1", "TwiceBox.new.keep"]
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, (body, _)| ["app/models/#{name.downcase}_box.rb", "class #{name}Box\n  #{body}\nend\n"] }.merge(
    "app/models/low_box.rb" => "#{FORMS.fetch("Below").last}\n",
    "app/models/ahead_pick.rb" => "#{FORMS.fetch("Ahead").last}\n",
    "config/initializers/twice_box.rb" => "Rails.application.config.to_prepare do\n  TwiceBox.class_eval { def keep(item = \"x\") = item }\nend\n",
    "app/models/box_caller.rb" => "class BoxCaller\n#{FORMS.map { |name, (_, call)| "  def #{name.downcase}\n    #{call}\n  end\n" }.join}end\n"
  )
}.freeze
CASES = [
  ["DV1 a method of the class", nil, "1", "PlainBox#keep(item)"],
  ["DV2 a method of Ruby's", nil, "Time.now", "NamedBox#keep(item)"],
  ["DV3 a method of the class itself", nil, "1", "SharedBox.self.keep(item)"],
  ["DV4 a class below with its own", nil, "\"x\"", "BelowBox#keep(item)"],
  ["DV5 a method of one object", nil, "\"x\"", "LoneBox#keep(item)"],
  ["DV6 a method made while the app runs", nil, "\"x\"", "MadeBox#keep(item)"],
  ["DV7 a module in front", nil, "\"x\"", "AheadBox#keep(item)"],
  ["DV8 a constant given again", nil, "\"x\"", "LateBox#keep(item)"],
  ["DV9 a variable that may be nil", nil, "nil", "EmptyBox#keep(item)"],
  ["DV10 a method written twice", nil, "\"x\"", "TwiceBox#keep(item)"]
].freeze
