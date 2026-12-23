# frozen_string_literal: true

# A method of a module that a text runs on an object without the module.
SHOP = {
  "write" => {
    "app/models/plain_reader.rb" => "class PlainReader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/helpers/plain_helper.rb" => "module PlainHelper\n  def handed_plain = PlainReader.new(self)\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend\n    one = 'handed_plain'\nInteger.define_method(one, Object.new.extend(PlainHelper).method(one))\n  end\nend\n"
  }
}.freeze
CASES = [
  ["MS a helper's method, computed", nil, "1", "PlainReader#initialize(item)"]
].freeze
