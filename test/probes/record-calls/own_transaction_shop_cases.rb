# A save, a destroy, and a touch give what the record's own
# with_transaction_returning_status gives.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  def with_transaction_returning_status = (super; :odd)\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.create!(code: "kept", percent: 1).destroy
      def k1 = Coupon.first!.touch
      def k2 = Coupon.first!.save
      def k3 = Coupon.first!.update(percent: 3)

    RUBY
  ]
}.freeze
CASES = [
  ["destroy", nil, ":odd", "Customer#k0"],
  ["touch", nil, ":odd", "Customer#k1"],
  ["save", nil, ":odd", "Customer#k2"],
  ["update", nil, ":odd", "Customer#k3"]
].freeze
