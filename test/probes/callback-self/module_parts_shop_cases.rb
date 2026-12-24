# frozen_string_literal: true

# A method of a module that a text runs on an object without the module.
SHOP = {
  "write" => {
    "app/models/parts_reader.rb" => "class PartsReader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/helpers/parts_helper.rb" => "module PartsHelper\n  def handed_parts = PartsReader.new(self)\nend\n",
    "app/models/parts_taker.rb" => "class PartsTaker\n  def self.lend\n    Integer.define_method(:lent, Object.new.extend(PartsHelper).public_method('handed_' 'parts'))\n  end\nend\n"
  }
}.freeze
CASES = [
  ["MS a helper's method, in parts", nil, "1", "PartsReader#initialize(item)"]
].freeze
