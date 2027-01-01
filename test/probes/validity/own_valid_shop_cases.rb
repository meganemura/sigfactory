# A record's class may define valid? again, after the boot too.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/odd_validity.rb" => "Coupon.define_method(:valid?) { |*| :odd }\n" },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.new.valid?
      def k1 = Coupon.new.invalid?

    RUBY
  ]
}.freeze
CASES = [
  ["valid? defined again after the boot", nil, ":odd", "Customer#k0"],
  ["the other question stays a bool", nil, "false", "Customer#k1"]
].freeze
