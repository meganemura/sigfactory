# The block that a class method of a model runs, in the relation of chosen
# columns it was called on. The value is what Active Record 8.1 gives at run
# time for one order in SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY
      class Projection
        def read = Order.first!.id
        def total = Order.select(:status).within { read }
      end
    RUBY
  },
  "insert" => [
    ["app/models/order.rb", "  belongs_to :customer", "\n  def self.within = yield\n"]
  ]
}.freeze
CASES = [
  ["the method that the block runs", nil, "nil", "Projection#read"]
].freeze
