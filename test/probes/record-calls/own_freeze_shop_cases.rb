# destroy ends in the record's own freeze, so a model that answers it with
# another value gives that value.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  def freeze = (super; :odd)\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.create!(code: "kept", percent: 1).destroy
      def k1 = Coupon.create!(code: "kept", percent: 1).destroy!

    RUBY
  ]
}.freeze
CASES = [
  ["destroy with an own freeze", nil, ":odd", "Customer#k0"],
  ["destroy! with an own freeze", nil, ":odd", "Customer#k1"]
].freeze
