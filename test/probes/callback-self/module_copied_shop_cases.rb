# frozen_string_literal: true

# A method of a module that a text runs on an object without the module.
SHOP = {
  "write" => {
    "app/models/plain_reader.rb" => "class PlainReader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n",
    "app/helpers/plain_helper.rb" => "module PlainHelper\n  def handed_plain = PlainReader.new(self)\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend = PlainHelper.send(:module_function, :handed_plain)\nend\n"
  }
}.freeze
CASES = [
  ["MS a helper's method, copied", nil, "module PlainHelper; end; PlainHelper", "PlainReader#initialize(item)"]
].freeze
