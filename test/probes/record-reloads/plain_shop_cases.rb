# reload gives the record it is called on, whatever the record was before.
# The values are what a run of Active Record 8.1 gives, whose Instance
# names the class first.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def r0 = Coupon.first!.reload
      def r1 = Coupon.create!(code: "kept", percent: 1).reload.id
      def r2 = Coupon.first!.reload(lock: true).percent
      def r3 = reload.email

    RUBY
  ]
}.freeze
CASES = [
  ["reload", nil, "Instance[[\"Coupon\"]]", "Customer#r0"],
  ["the id of a created record", nil, "1", "Customer#r1"],
  ["reload with a lock", nil, "1", "Customer#r2"],
  ["a column after a reload of self", nil, "\"kept\"", "Customer#r3"]
].freeze
