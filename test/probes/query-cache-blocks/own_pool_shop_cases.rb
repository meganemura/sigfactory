# uncached gives what the pool gives for the block, and the app may give a
# model a pool of its own, or the pool's class another body.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/odd_pools.rb" => "ActiveRecord::ConnectionAdapters::ConnectionPool.define_method(:enable_query_cache) { |&block| block.call; :odd }\n" },
  "insert" => [
    ["app/models/coupon.rb", "  attribute :code", "  def self.connection_pool = Class.new { def disable_query_cache(**) = :odd }.new\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.uncached { 1 }
      def k1 = Customer.cache { 1 }

    RUBY
  ]
}.freeze
CASES = [
  ["a pool of the model's own", nil, ":odd", "Customer#k0"],
  ["another body on the pool's class after the boot", nil, ":odd", "Customer#k1"]
].freeze
