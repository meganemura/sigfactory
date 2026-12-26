# A freeze that a method of the app defines after the boot, which the booted
# app cannot show.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = (Coupon.define_method(:freeze) { :odd }; Coupon.create!(code: "kept", percent: 1).destroy)

    RUBY
  ]
}.freeze
CASES = [
  ["destroy with a later freeze", nil, ":odd", "Customer#k0"]
].freeze
