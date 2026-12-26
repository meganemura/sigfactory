# frozen_string_literal: true

# A method of a module that a text runs on an object without the module.
SHOP = {
  "write" => {
    "app/models/plain_reader.rb" => "class PlainReader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/helpers/plain_helper.rb" => "module PlainHelper\n  def handed_plain = PlainReader.new(self)\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend\n    PlainHelper.instance_method(:handed_plain).bind_call(1)\n  end\nend\n"
  }
}.freeze
CASES = [
  ["MS a helper's method, unbound", nil, "1", "PlainReader#initialize(item)"]
].freeze
