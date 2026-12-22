# A relation hands a class method of its model on with itself as the
# model's scope, so count there counts what the relation groups. A named
# scope may group, too. The values are what Active Record 8.1 gives at run
# time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def s0 = Order.by_status.count
      def s1 = Order.by_status.where(id: 0).size
      def s4
        orders = Order.where(id: 0)
        orders.merge!(Order.group(:status))
        orders.count
      end
      def s2 = Order.group(:status).total

    RUBY
    ["app/models/order.rb", "  include Printable", <<~RUBY.gsub(/^(?=.)/, "  ")]
      scope :by_status, -> { group(:status) }
      def self.total = where(id: 0).count
    RUBY
  ]
}.freeze
CASES = [
  ["s0 a named scope groups, count", nil, "{}", "Customer#s0"],
  ["s1 a named scope groups, size", nil, "{}", "Customer#s1"],
  ["s4 a grouped relation merged in place", nil, "{}", "Customer#s4"],
  ["s2 a class method through a grouped relation", nil, "{}", "Order.total"]
].freeze
