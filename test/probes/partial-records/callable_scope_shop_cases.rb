# A scope that a class answers.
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
    ["app/models/order.rb", "  belongs_to :customer", "\n  class Slim\n    def self.call = Order.select(:status)\n  end\n  scope :slim, Slim\n  def self.key = first!.id\n"]
  ]
}.freeze
CASES = [
  ["the id after a scope that a class answers", nil, "nil", "Order.key"]
].freeze
