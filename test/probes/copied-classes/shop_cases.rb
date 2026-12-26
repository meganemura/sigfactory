# frozen_string_literal: true

# A copy of a class is another class with the same methods, so what it makes
# public is public on its own objects alone. The app's plain text gives "a" to
# the private method, and the copy gives 1.
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/models/crate.rb" => "class Crate\n  def self.kept = new.go\n  def go = stowcrate(\"a\")\n\n  private\n\n  def stowcrate(item) = item.to_s\nend\n",
  "app/models/crate_shelf.rb" => "CrateShelf = Crate.clone\nclass CrateShelf\n  public(*private_instance_methods.grep(/\\Astowc/))\nend\nclass CrateUse\n  def odd(box) = box.stowcrate(1)\nend\n"
} }.freeze
CASES = [
  ["a copy of the class makes it public", nil, "1", "Crate#stowcrate(item)"]
].freeze
