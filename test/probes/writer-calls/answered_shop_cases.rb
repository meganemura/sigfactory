# frozen_string_literal: true

# A library answers a bare name that another class of the app defines.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/packed_bin.rb" => "class PackedBin < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :boxed\n  def self.kept = new.tap { _1.boxed = \"a\" }\nend\n",
    "app/models/plain_bin.rb" => "class PlainBin < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :boxed\n  def self.kept = new.tap { _1.boxed = \"a\" }\nend\n",
    "app/models/lid.rb" => "class Lid\n  def to_h = { quantity: 1 }\nend\n",
    "app/models/packing_desk.rb" => "class PackingDesk < Hash\n  def go = PackedBin.new(to_h)\nend\n"
  }
}.freeze
CASES = [
  ["WC a hash answered", nil, "1", "PackedBin#boxed"],
  ["WC another record beside it", nil, "\"a\"", "PlainBin#boxed"]
].freeze
