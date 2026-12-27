# frozen_string_literal: true

# The owner remains persisted, but it caches a record without an id.
BUILDS = ["target.build_order", "target.order = Order.new", "target.assign_attributes(order: Order.new)"].freeze
BODIES = BUILDS.product([false, true], [false, true]).map do |change, cached, aliased|
  ["item = LineItem.first!", ("item.order" if cached), ("other = item" if aliased),
   change.sub("target", aliased ? "other" : "item"), "item.order.id"].compact.join("; ")
end.freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/built_read.rb" => [
      "class BuiltRead",
      *BODIES.map.with_index { |body, i| "  def self.read#{i}; #{body}; end" },
      "  def self.direct = LineItem.first!.build_order.id",
      "  def self.after_reload; item = LineItem.first!; item.build_order; item.reload.order.id.value; end",
      "end"
    ].join("\n")
  }
}.freeze
CASES = BODIES.each_index.map { |i| ["a cached record #{i}", nil, "nil", "BuiltRead.read#{i}"] }.concat([
  ["a freshly built record", nil, "nil", "BuiltRead.direct"],
  ["reloading the original row", nil, "1", "BuiltRead.after_reload"]
]).freeze
