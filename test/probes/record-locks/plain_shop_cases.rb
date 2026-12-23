# with_lock gives what its block gives, or nil where the block raises
# ActiveRecord::Rollback.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.first!.with_lock { 1 }
      def k1 = Coupon.first!.with_lock { raise ActiveRecord::Rollback }
      def k2 = Coupon.first!.with_lock("FOR UPDATE", requires_new: true) { "a" }
      def k3(any) = Coupon.first!.with_lock { any ? next(:early) : 1 }

    RUBY
  ]
}.freeze
CASES = [
  ["the value of the block", nil, "1", "Customer#k0"],
  ["a rollback", nil, "nil", "Customer#k1"],
  ["a lock and options of the transaction", nil, "\"a\"", "Customer#k2"],
  ["an early end of the block", nil, ":early", "Customer#k3"]
].freeze
