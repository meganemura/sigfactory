# The query methods that give a relation, in chains. The values are what Active Record 8.1 gives at run
# time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]],
      def s1 = orders.limit(1).offset(2).class.name
      def s2 = Order.limit(1).to_a
      def s4 = Order.unscoped { 1 }
      def s5 = Order.having(nil).count
      def s6 = Order.limit(1).group(:status).count
      def s7 = Order.unscoped.reverse_order.first
      def s8 = orders.load.to_a

    RUBY
}.freeze
CASES = [
  ["s1 a chain on a collection", nil, "\"Order::ActiveRecord_AssociationRelation\"", "Customer#s1"],
  ["s2 the records after limit", nil, "[]", "Customer#s2"],
  ["s4 unscoped with a block", nil, "1", "Customer#s4"],
  ["s5 having with nothing", nil, "0", "Customer#s5"],
  ["s6 a group after limit", nil, "{}", "Customer#s6"],
  ["s7 the first of a reversed relation", nil, "nil", "Customer#s7"],
  ["s8 the records after load", nil, "[]", "Customer#s8"]
].freeze
