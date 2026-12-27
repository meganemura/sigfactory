# A short query gives nil at either position, with or without a block.
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def o0 = Order.where(id: 0).third
      def o1 = Order.where(id: 0).fourth { 1 }
      def o2 = orders.where(id: 0).third { 1 }
      def o3 = orders.where(id: 0).fourth

    RUBY
  ]
}.freeze
CASES = [
  ["third on a relation", nil, "nil", "Customer#o0"],
  ["fourth on a relation", nil, "nil", "Customer#o1"],
  ["third on an association relation", nil, "nil", "Customer#o2"],
  ["fourth on an association relation", nil, "nil", "Customer#o3"]
].freeze
