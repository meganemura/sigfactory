# With no rows a grouped proxy gives an empty hash. A different model's
# ungrouped count still returns an integer.
SHOP = {
  "insert" => [
    ["app/models/order.rb", "  include Printable", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def grouped_counts
        groups = [LineItem.group(:sku)]
        lines = line_items
        lines.scope.merge!(groups.first)
        lines.count(:quantity)
      end

      def other_count = Coupon.count

    RUBY
  ]
}.freeze
CASES = [
  ["group merged from an array", nil, "{}", "Order#grouped_counts"],
  ["unrelated count", nil, "0", "Order#other_count"]
].freeze
