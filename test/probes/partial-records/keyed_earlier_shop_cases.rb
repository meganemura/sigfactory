# A value from before a change is a bare Object for a column that the
# query left out, and `customer_changed?` is nil there: one text that names
# such a reader keeps every `select` of the model untyped, and leaves the
# other models alone. The values are what Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def e0 = Customer.select(:id, :name).first!.name
      def e1 = Order.select(:id).first!.status_was
      def e2 = Order.select(:id).first!.status_in_database
      def e3 = Order.select(:id).first!.customer_changed?
      def e4 = LineItem.select(:id).first!.order_changed?
      def e5 = orders.select(:id).map(&:status_was).first

    RUBY
  ]
}.freeze
CASES = [
  ["e0 control: another model", nil, "\"a\"", "Customer#e0"],
  ["e1 the value before a change", nil, "Object.new", "Customer#e1"],
  ["e2 the value in the database", nil, "Object.new", "Customer#e2"],
  ["e3 whether the customer changed", nil, "nil", "Customer#e3"],
  ["e4 a link alone", nil, "nil", "Customer#e4"],
  ["e5 by a symbol", nil, "Object.new", "Customer#e5"]
].freeze
