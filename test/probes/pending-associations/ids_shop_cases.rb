# frozen_string_literal: true

# On a persisted order with one built, unsaved line item, reading the
# association ids loads the target. A subsequent pluck reads that target.
# The relation controls read a saved row with id 1 and sku "A".
SHOP = {
  "insert" => [
    ["app/models/order.rb", "  def summary", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def child_keys = line_items.build && line_item_ids
      def loaded_keys = line_items.pluck(:id)
      def loaded_codes = line_items.pluck(:sku)
      def loaded_counts = line_items.pluck(:quantity)
      def stored_keys = line_items.where(quantity: 1).pluck(:id)
      def stored_codes = LineItem.pluck(:sku)

    RUBY
  ]
}.freeze
CASES = [
  ["built child id", nil, "[nil]", "Order#child_keys"],
  ["loaded child id", nil, "[nil]", "Order#loaded_keys"],
  ["unset child code", nil, "[nil]", "Order#loaded_codes"],
  ["child count with a default", nil, "[1]", "Order#loaded_counts"],
  ["filtered relation", nil, "[1]", "Order#stored_keys"],
  ["model query", nil, '["A"]', "Order#stored_codes"]
].freeze
