# A grouped projection loads LineItem objects with a nil id. The plain
# collection on the same order still returns the row's integer id.
SHOP = {
  "insert" => [
    ["app/models/order.rb", "  has_many :line_items", <<~'SOURCE'.gsub(/^(?=.)/, "  ")]
      has_many :grouped_lines, -> { group(:quantity).select("count(*) as n, quantity") }, class_name: "LineItem"

      def scoped_take_id = grouped_lines.where(quantity: 2).scoping { LineItem.take!.id }
      def scoped_lookup_id = grouped_lines.where(quantity: 2).scoping { LineItem.all.find_by!(id: 1).id }
      def scoped_plain_id = grouped_lines.where(quantity: 2).scoping(all_queries: true) { line_items.find(1).id }
      def scoped_id = grouped_lines.where(quantity: 2).scoping { LineItem.find(1).id }
      def scoped_relation_id = grouped_lines.where(quantity: 2).scoping { LineItem.all.find(1).id }
      def projected_id = grouped_lines.find(1).id
      def filtered_id = grouped_lines.where(quantity: 2).find(1).id

    SOURCE
  ]
}.freeze
CASES = [
  ["Scoped contract projects away the id", nil, "nil", "Order#scoped_take_id"],
  ["Scoped lookup projects away the id", nil, "nil", "Order#scoped_lookup_id"],
  ["Global scope reaches a plain proxy", nil, "nil", "Order#scoped_plain_id"],
  ["Scoped class projects away the id", nil, "nil", "Order#scoped_id"],
  ["Scoped relation projects away the id", nil, "nil", "Order#scoped_relation_id"],
  ["Grouped proxy projects away the id", nil, "nil", "Order#projected_id"],
  ["Grouped association relation projects away the id", nil, "nil", "Order#filtered_id"]
].freeze
