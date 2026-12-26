# A record's transaction is its class's, which a model may define again,
# after the boot too.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/odd_transactions.rb" => "Coupon.define_singleton_method(:transaction) { |*, **, &block| super(&block); :odd }\n" },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.first!.with_lock { 1 }

    RUBY
  ]
}.freeze
CASES = [["the class's transaction defined again after the boot", nil, ":odd", "Customer#k0"]].freeze
