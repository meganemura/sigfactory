# As keyed_list_shop_cases.rb, through the Hash that holds the list alone.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      def p1 = Order.select(:id, :status).tap { |all| all.values[:select].shift }.first!.id

    RUBY
  ]
}.freeze
CASES = [["p1 the list out of the Hash", nil, "nil", "Customer#p1"]].freeze
