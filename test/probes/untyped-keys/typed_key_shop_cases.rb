# frozen_string_literal: true

# The key of a coupon has a type here. Rails drops a nil and an id given
# twice before it counts the ids, so several ids may give one record.
FINDS = {
  "one id" => "Coupon.find(1)",
  "one id as text" => 'Coupon.find("1")',
  "a list of one id" => "Coupon.find([1])",
  "an empty list" => "Coupon.find([])",
  "several ids" => "Coupon.find(1, 2)",
  "the same id twice" => "Coupon.find(1, 1)",
  "an id and a nil" => "Coupon.find(1, nil)",
  "a list or one id" => "Coupon.find(Time.now.to_i.zero? ? 1 : [1])",
  "a splat" => "Coupon.find(*[1])"
}.freeze
ONE = ["one id", "one id as text", "the same id twice", "an id and a nil"].freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/key_finds.rb" => [
      "class KeyFinds",
      *FINDS.values.map.with_index { |find, i| "  def self.find#{i}; #{find}; end" },
      "end"
    ].join("\n")
  }
}.freeze
CASES = FINDS.keys.map.with_index { |name, i| [name, nil, ONE.include?(name) ? "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object]]" : "[]", "KeyFinds.find#{i}"] }.freeze
