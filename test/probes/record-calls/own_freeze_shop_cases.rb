# Both delete and destroy end in the record's own freeze, so a model that answers it with
# another value gives that value.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  def freeze = (super; :odd)\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k2 = Coupon.new.delete
      def k0 = Coupon.create!(code: "kept", percent: 1).destroy
      def k1 = Coupon.create!(code: "kept", percent: 1).destroy!

    RUBY
  ]
}.freeze
CASES = [
  ["delete with an own freeze", nil, ":odd", "Customer#k2"],
  ["destroy with an own freeze", nil, ":odd", "Customer#k0"],
  ["destroy! with an own freeze", nil, ":odd", "Customer#k1"]
].freeze
