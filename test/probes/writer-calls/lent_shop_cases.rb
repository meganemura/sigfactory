# frozen_string_literal: true

# A class hands its `new` to the record's.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/packed_bin.rb" => "class PackedBin < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :boxed\n  def self.kept = new.tap { _1.boxed = \"a\" }\nend\n",
    "app/models/lid.rb" => "class Lid\n  class << self\n    delegate :new, to: :PackedBin\n  end\nend\n",
    "app/models/packing_desk.rb" => "class PackingDesk\n  def go(text) = Lid.new(JSON.parse(text))\nend\n"
  }
}.freeze
CASES = [
  ["WC a hash lent", nil, "1", "PackedBin#boxed"]
].freeze
