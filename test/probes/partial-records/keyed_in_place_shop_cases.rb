# A relation of `select(:id)` that code gives other columns in place.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def p1 = Order.select(:id).tap { _1.select_values = [:status] }.first!.id
      def p2 = Order.select(:id).first!.id
      def p3
        rows = LineItem.select(:id)
        rows.reselect!(:quantity)
        rows.first!.id
      end

    RUBY
  ]
}.freeze
CASES = [
  ["p1 the list of columns written", nil, "nil", "Customer#p1"],
  ["p2 any other query", nil, "nil", "Customer#p2"],
  ["p3 reselect!", nil, "nil", "Customer#p3"]
].freeze
