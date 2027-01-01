# dom_id gives a String for a record and for a class, with a prefix and
# without.
# The values are what a run of Action View 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      include ActionView::RecordIdentifier

      def k0 = dom_id(Coupon.new)
      def k1 = dom_id(Coupon, :edit)
      def k2 = ActionView::RecordIdentifier.dom_id(Coupon)

    RUBY
  ]
}.freeze
CASES = [
  ["a new record", nil, "\"new_coupon\"", "Customer#k0"],
  ["a class with a prefix", nil, "\"edit_coupon\"", "Customer#k1"],
  ["a call on the module", nil, "\"new_coupon\"", "Customer#k2"]
].freeze
