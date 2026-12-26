# frozen_string_literal: true

# A method of the app's adds a key to the hash that the record gets next.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/packed_bin.rb" => "class PackedBin < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :boxed\n  def self.kept = new.tap { _1.boxed = \"a\" }\nend\n",
    "app/models/plain_bin.rb" => "class PlainBin < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :boxed\n  def self.kept = new.tap { _1.boxed = \"a\" }\nend\n",
    "app/models/filler.rb" => "class Filler\n  def initialize(row, name) = row[name] = 1\nend\n",
    "app/models/packing_desk.rb" => "class PackingDesk\n  def go(name)\n    row = { quantity: 1 }\n    Filler.new(row, name)\n    PackedBin.new(row)\n  end\nend\n"
  }
}.freeze
CASES = [
  ["WC a hash handed", nil, "1", "PackedBin#boxed"],
  ["WC another record beside it", nil, "\"a\"", "PlainBin#boxed"]
].freeze
