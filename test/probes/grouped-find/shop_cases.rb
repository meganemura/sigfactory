# A grouped has_many selects a subset of columns, and Active Record still
# builds the model. The id reader is typed Integer, and the record that
# find, a select block, the plain relation's first, or that relation's
# each under the association's scoping gives has id nil. probe_id reads that reader, so the case checks
# the type sigfactory writes for the column.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/order.rb", "  has_many :line_items, dependent: :destroy, inverse_of: :order", <<~RUBY],
      has_many :grouped_lines, -> { group(:quantity).select("count(*) as n, quantity") }, class_name: "LineItem"

    RUBY
    ["app/models/line_item.rb", "  belongs_to :order", <<~RUBY]
      def probe_id = id

    RUBY
  ]
}.freeze
CASES = [
  ["plain line item id, control", nil, "1", "LineItem#probe_id"],
  ["grouped find id", nil, "nil", "LineItem#probe_id"],
  ["grouped select id", nil, "nil", "LineItem#probe_id"],
  ["scoped relation first id", nil, "nil", "LineItem#probe_id"],
  ["scoped relation each id", nil, "nil", "LineItem#probe_id"]
].freeze
