# A grouped projection loads LineItem objects with a nil id. The plain
# collection on the same order still returns the row's integer id.
SHOP = {
  "insert" => [
    ["app/models/order.rb", "  has_many :line_items", <<~'SOURCE'.gsub(/^(?=.)/, "  ")]
      has_many :grouped_lines, -> { group(:quantity).select("count(*) as n, quantity") }, class_name: "LineItem"

      def projected_id = grouped_lines.find(1).id
      def filtered_id = grouped_lines.where(quantity: 2).find(1).id

    SOURCE
  ]
}.freeze
CASES = [
  ["Grouped proxy projects away the id", nil, "nil", "Order#projected_id"],
  ["Grouped association relation projects away the id", nil, "nil", "Order#filtered_id"]
].freeze
