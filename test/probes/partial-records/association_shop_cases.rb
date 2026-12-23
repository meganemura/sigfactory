# An association whose scope gives chosen columns, where a class method of
# its model runs. The value is what Active Record 8.1 gives at run time for
# one order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY
      class Projection
        def total(customer) = customer.thin_orders.key
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  has_many :orders, -> { order(:placed_at) }, dependent: :destroy, extend: OrderListing", "\n  has_many :thin_orders, -> { select(:status) }, class_name: \"Order\"\n"],
    ["app/models/order.rb", "  belongs_to :customer", "\n  def self.key = first!.id\n"]
  ]
}.freeze
CASES = [
  ["the id through an association of chosen columns", nil, "nil", "Order.key"]
].freeze
