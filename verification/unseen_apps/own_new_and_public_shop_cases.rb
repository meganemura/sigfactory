# frozen_string_literal: true

# A `super` in a class's own `new`, and a `public(*names)` in a class body, where the class is Pack by
# another name, or one that the text does not show below it. The app's plain text gives "a" to
# `Pack#initialize(given)` and to the private `Pack#stowpack(given)`; the form gives 1. One form a shop: ONLY names it.
PACK = <<~RUBY
  class Pack
    def self.kept = new("a").go
    def initialize(given) = @given = given
    def go = stowpack("a")
    private

    def stowpack(given) = given.to_s
  end
RUBY
NAMES = "Pack::NAMES"
own_new = ->(name, head) { "#{head}class #{name}\n  def self.new(*) = super(1)\nend\n" }
open_up = ->(name, head) { "#{head}class #{name}\n  public(*private_instance_methods.grep(/\\Astow/))\nend\nclass PackUse\n  def odd(box) = box.stowpack(1)\nend\n" }
heads = {
  "other" => ["PackShelf", ""],
  "below" => ["PackShelf < Pack", ""],
  "named" => ["PackShelf", "PackShelf = Pack\n"],
  "copied" => ["PackShelf", "PackShelf = Pack.clone\n"],
  "made" => ["PackShelf", "PackShelf = Class.new(Pack)\n"],
  "chosen" => ["PackShelf < PackAbove", "PackAbove = [Pack].first\n"],
  "got" => ["PackShelf", "PackShelf = Object.const_get(:Pack)\n"]
}
FORMS = {
  **heads.to_h { |key, (name, head)| ["new_#{key}", [own_new.(name, head), "Pack#initialize(given)"]] },
  **heads.to_h { |key, (name, head)| ["public_#{key}", [open_up.(name, head), "Pack#stowpack(given)"]] },
  "new_nested" => ["module PackShelf\n  Area = ::Pack\n  class Area\n    def self.new(*) = super(1)\n  end\nend\n", "Pack#initialize(given)"],
  "new_above" => ["class PackShelf\n  def self.new(given) = Pack.new(given)\n  def self.kept = new(\"a\")\nend\nclass PackDeep < PackShelf\n  def self.new(*) = super(1)\nend\n", "PackShelf.new(given)"],
  "new_above_again" => ["class PackShelf\n  def self.new(given) = Pack.new(given)\n  def self.kept = new(\"a\")\nend\nclass PackDeep < PackShelf\n  def self.new(*) = super(1)\nend\n", "Pack#initialize(given)"],
  "public_mixed" => ["module PackBase\n  def self.go(box) = box\n  def goes = basepack(\"a\")\n  private\n\n  def basepack(given) = given.to_s\nend\nmodule PackShelf\n  include PackBase\n  public(*private_instance_methods.grep(/\\Abase/))\nend\nclass PackNote\n  include PackShelf\nend\nclass PackUse\n  def odd(box) = box.basepack(1)\nend\n", "PackBase#basepack(given)"],
  "public_mixed_right" => ["module PackBase\n  def goes = basepack(\"a\")\n  private\n\n  def basepack(given) = given.to_s\nend\nmodule PackShelf\n  include PackBase\nend\nclass PackNote\n  include PackShelf\nend\n", "PackBase#basepack(given)"]
}.freeze
only = ENV.fetch("ONLY", "new_other")
text, target = FORMS.fetch(only)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/pack.rb" => PACK, "app/models/pack_shelf.rb" => text } }.freeze
CASES = [[only, nil, only.match?(/other|right/) ? "\"a\"" : "1", target]].freeze
