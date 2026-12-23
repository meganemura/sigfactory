# A scope written with a proc, which gives chosen columns.
# The value is what Active Record 8.1 gives at run time for one order in
# SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY
      class Projection
        def total = Order.slim.key
      end
    RUBY
  },
  "insert" => [
    ["app/models/order.rb", "  belongs_to :customer", "\n  scope :slim, proc { select(:status) }\n  def self.key = first!.id\n"]
  ]
}.freeze
CASES = [
  ["the id after a scope written with a proc", nil, "nil", "Order.key"]
].freeze
