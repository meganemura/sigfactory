# frozen_string_literal: true

# A parameter takes the type of a default that is no literal (DefaultValues).
# DV1 to DV3 are the controls, which keep a type with
# SIGFACTORY_CLOSED_WORLD=1. In the others the expression gives something
# else on some object, by one more way. An expression runs without the app,
# so it writes the value that the app gives.
FORMS = {
  "Plain" => ["def stow_item(item = pick_plain) = item\n  def pick_plain = 1", "PlainBox.new.stow_item"],
  "Named" => ["def stow_item(item: Time.now) = item", "NamedBox.new.stow_item"],
  "Shared" => ["def self.stow_item(item = pick_shared) = item\n  def self.pick_shared = 1", "SharedBox.stow_item"],
  "Below" => ["def stow_item(item = pick_below) = item\n  def pick_below = 1", "LowBox.new.stow_item", "class LowBox < BelowBox\n  def pick_below = \"x\"\nend"],
  "Lone" => ["def stow_item(item = pick_lone) = item\n  def pick_lone = 1", "box = LoneBox.new\n    def box.pick_lone = \"x\"\n    box.stow_item"],
  "Made" => ["def stow_item(item = pick_made) = item\n  def pick_made = 1", "MadeBox.define_method(:pick_made) { \"x\" }\n    MadeBox.new.stow_item"],
  "Ahead" => ["prepend AheadPick\n  def stow_item(item = pick_ahead) = item\n  def pick_ahead = 1", "AheadBox.new.stow_item", "module AheadPick\n  def pick_ahead = \"x\"\nend"],
  "Late" => ["LATE = 1\n  def stow_item(item = LATE) = item", "LateBox.send(:remove_const, :LATE)\n    LateBox.const_set(:LATE, \"x\")\n    LateBox.new.stow_item"],
  "Empty" => ["attr_writer :size\n  def stow_item(item = @size) = item", "box = EmptyBox.new\n    box.size = 1\n    EmptyBox.new.stow_item"],
  "Early" => ["def initialize\n    @first = stow_item\n    @size = 1\n  end\n  attr_reader :first\n  def stow_item(item = @size) = item", "EarlyBox.new.first"],
  "Shade" => ["def size = 1\n  def stow_item(size = \"x\", item = size.then { |size| size }) = item", "ShadeBox.new.stow_item"]
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, (body, _)| ["app/models/#{name.downcase}_box.rb", "class #{name}Box\n  #{body}\nend\n"] }.merge(
    "app/models/low_box.rb" => "#{FORMS.fetch("Below").last}\n",
    "app/models/ahead_pick.rb" => "#{FORMS.fetch("Ahead").last}\n",
    "app/models/box_caller.rb" => "class BoxCaller\n#{FORMS.map { |name, (_, call)| "  def #{name.downcase}\n    #{call}\n  end\n" }.join}end\n"
  )
}.freeze
CASES = [
  ["DV1 a method of the class", nil, "1", "PlainBox#stow_item(item)"],
  ["DV2 a method of Ruby's", nil, "Time.now", "NamedBox#stow_item(item)"],
  ["DV3 a method of the class itself", nil, "1", "SharedBox.self.stow_item(item)"],
  ["DV4 a class below with its own", nil, "\"x\"", "BelowBox#stow_item(item)"],
  ["DV5 a method of one object", nil, "\"x\"", "LoneBox#stow_item(item)"],
  ["DV6 a method made while the app runs", nil, "\"x\"", "MadeBox#stow_item(item)"],
  ["DV7 a module in front", nil, "\"x\"", "AheadBox#stow_item(item)"],
  ["DV8 a constant given again", nil, "\"x\"", "LateBox#stow_item(item)"],
  ["DV9 a variable that may be nil", nil, "nil", "EmptyBox#stow_item(item)"],
  ["DV10 a variable read before its write", nil, "nil", "EarlyBox#stow_item(item)"],
  ["DV11 a block with a parameter of the same name", nil, "\"x\"", "ShadeBox#stow_item(item)"]
].freeze
