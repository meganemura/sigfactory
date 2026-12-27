# frozen_string_literal: true

# A row still counts as persisted after an in-memory edit. In the
# fixture each edit makes the association nil until the next reload.
EDITS = [
  "target.order = nil",
  "target.order_id = nil",
  "target[:order_id] = nil",
  "target.assign_attributes(order_id: nil)",
  "target.attributes = { order: nil }",
  "target.write_attribute(:order_id, nil)"
].freeze

EXAMPLES = EDITS.product([false, true], [false, true]).map do |edit, cached, aliased|
  ["item = LineItem.first!", ("item.order" if cached), ("other = item" if aliased),
   edit.sub("target", aliased ? "other" : "item"), "item.order"].compact.join("; ")
end.freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/pending_read.rb" => [
      "class PendingRead",
      *EXAMPLES.map.with_index { |body, i| "  def self.read#{i}; #{body}; end" },
      "  def self.unchanged = LineItem.first!.sku",
      "end"
    ].join("\n")
  }
}.freeze
CASES = EXAMPLES.each_index.map { |i| ["pending association #{i}", nil, "nil", "PendingRead.read#{i}"] }
                .push(["another attribute", nil, "'A'", "PendingRead.unchanged"]).freeze
