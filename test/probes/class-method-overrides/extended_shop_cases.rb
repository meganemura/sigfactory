# The same class methods as own_shop_cases.rb, in a module the model
# extends. The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_queries.rb" => <<~RUBY
      module OddQueries
        def first(*, **) = :odd
        def last(*, **) = :odd
        def take(*, **) = :odd
        def find(*, **) = :odd
        def where(*, **) = :odd
        def limit(*, **) = :odd
        def count(*, **) = :odd
        def any?(*, **) = :odd
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def m0 = Coupon.first
      def m1 = Coupon.last
      def m2 = Coupon.take
      def m3 = Coupon.find(1)
      def m4 = Coupon.where(id: 1)
      def m5 = Coupon.limit(1)
      def m6 = Coupon.count
      def m7 = Coupon.any?

    RUBY
    ["app/models/coupon.rb", "  attribute :code", "  extend OddQueries\n"]
  ]
}.freeze
CASES = [
  ["extended first", nil, ":odd", "Customer#m0"],
  ["extended last", nil, ":odd", "Customer#m1"],
  ["extended take", nil, ":odd", "Customer#m2"],
  ["extended find", nil, ":odd", "Customer#m3"],
  ["extended where", nil, ":odd", "Customer#m4"],
  ["extended limit", nil, ":odd", "Customer#m5"],
  ["extended count", nil, ":odd", "Customer#m6"],
  ["extended any?", nil, ":odd", "Customer#m7"]
].freeze
