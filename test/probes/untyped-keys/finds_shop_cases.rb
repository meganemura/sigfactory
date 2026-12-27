# frozen_string_literal: true

# A text that gives a record a method of its own while the app runs takes the
# type of the key away. `find` with an Array gives an Array all the same.
FINDS = {
  "one id" => "LineItem.find(1)",
  "one id as text" => 'LineItem.find("1")',
  "a list of one id" => "LineItem.find([1])",
  "an empty list" => "LineItem.find([])",
  "several ids" => "LineItem.find(1, 2)",
  "the same id twice" => "LineItem.find(1, 1)",
  "an id and a nil" => "LineItem.find(1, nil)",
  "a list on a relation" => "LineItem.where(quantity: 1).find([1])",
  "a list on a collection" => "Order.first!.line_items.find([1])",
  "a list or one id" => "LineItem.find(Time.now.to_i.zero? ? 1 : [1])",
  "a splat" => "LineItem.find(*[1])"
}.freeze
ONE = ["one id", "one id as text", "the same id twice", "an id and a nil"].freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/finds.rb" => [
      "class Finds",
      "  def self.copied = LineItem.new.becomes(LineItem)",
      *FINDS.values.map.with_index { |find, i| "  def self.find#{i}; #{find}; end" },
      "end"
    ].join("\n")
  }
}.freeze
CASES = FINDS.keys.map.with_index { |name, i| [name, nil, ONE.include?(name) ? "Instance[%w[LineItem ApplicationRecord ActiveRecord::Base Object]]" : "[]", "Finds.find#{i}"] }.freeze
