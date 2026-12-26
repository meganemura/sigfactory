# frozen_string_literal: true

# Classes that a block opens in a booted app, which reads them as any other
# class. A def in one gets a type only where the block alone makes the class.
SHOP = {
  "write" => {
    "app/models/later.rb" => "module Later\n  def self.run = yield\nend\n",
    "app/models/crate.rb" => "Later.run do\n  class Crate\n    def title = \"t\"\n    class << self\n      def label = \"s\"\n    end\n  end\nend\n",
    "app/models/barrel.rb" => "2.times do\n  class Barrel\n    def title = \"t\"\n  end\nend\n",
    "app/models/outer.rb" => "module Outer\n  class Tray\n    def title = :out\n  end\nend\n",
    "app/models/tray.rb" => "Later.run do\n  class Tray\n    def title = \"t\"\n  end\nend\n",
    "app/models/chest.rb" => "class Chest\n  [1, \"a\"].each do |held|\n    define_method(:held) { held }\n    def title = \"t\"\n  end\nend\n",
    "app/models/basket.rb" => "Later.run do\n  class Basket\n    Later.run do\n      def inner = \"i\"\n    end\n  end\nend\n",
    "app/models/shelf.rb" => "class Shelf\n  def title = \"t\"\n  def label = title\nend\n[Shelf].each do |base|\n  class Ledge < base\n    def title = 1\n  end\nend\n",
    "app/models/spot.rb" => "Spot = Data.define(:x) do\n  def title = \"t\"\n  def x = 1.5\nend\n",
    "app/models/twice.rb" => "Later.run do\n  class Twice\n    def title = \"t\"\n  end\nend\nLater.run do\n  class Twice\n    def title = 1\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a class in a block", nil, "\"t\"", "Crate#title"],
  ["a class method in a block", nil, "\"s\"", "Crate.label"],
  ["a class in a block that runs twice", nil, "\"t\"", "Barrel#title"],
  ["another class of the last name", nil, "\"t\"", "Tray#title"],
  ["the other class", nil, ":out", "Outer::Tray#title"],
  ["a def straight in a block", nil, "\"t\"", "Chest#title"],
  ["a def in a block in the class", nil, "\"i\"", "Basket#inner"],
  ["a superclass the block holds", nil, "1", "Shelf#label"],
  ["a class below, from a block", nil, "1", "Ledge#title"],
  ["a Data class", nil, "\"t\"", "Spot#title"],
  ["a member a Data class replaces", nil, "1.5", "Spot#x"],
  ["a class two blocks open", nil, "1", "Twice#title"]
].freeze
