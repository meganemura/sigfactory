# uncached and cache give what their block gives, nil too.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.uncached { 1 }
      def k1 = Coupon.uncached(dirties: false) { Coupon.find_by(code: "none") }
      def k2(any) = Coupon.uncached { next :early if any; 1 }
      def k3 = Coupon.cache { "a" }
      def k4(any) = Coupon.uncached { break :out if any; 1 }
      def k5(&block) = Coupon.uncached(&block)

    RUBY
  ]
}.freeze
CASES = [
  ["the value of the block", nil, "1", "Customer#k0"],
  ["a block that gives nil", nil, "nil", "Customer#k1"],
  ["an early end of the block", nil, ":early", "Customer#k2"],
  ["the block of cache", nil, "\"a\"", "Customer#k3"],
  ["a block that leaves the call", nil, ":out", "Customer#k4"],
  ["a block that is handed on", nil, "2.5", "Customer#k5"]
].freeze
