# uncached and cache give what the pool gives for the block, and code may
# give a model another pool after the boot, or the pool's class another body.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "lib/odd_pools.rb" => <<~RUBY
      Coupon.define_singleton_method(:connection_pool) { Class.new { def disable_query_cache(**) = :odd }.new }
      ActiveRecord::ConnectionAdapters::ConnectionPool.define_method(:enable_query_cache) { |&block| block.call; :odd }
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.uncached { 1 }
      def k1 = Customer.cache { 1 }

    RUBY
  ]
}.freeze
CASES = [
  ["another pool of the model", nil, ":odd", "Customer#k0"],
  ["another body on the pool's class", nil, ":odd", "Customer#k1"]
].freeze
