# Active Support makes a method for each kind of callback, and the value of
# a save, a destroy, or a touch passes through it.
# The values are what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", "  def _run_destroy_callbacks(*) = (super; :odd)\n  def _run_touch_callbacks(*) = (super; :odd)\n  def _run_save_callbacks(*) = (super; :odd)\n\n"],
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def k0 = Coupon.create!(code: "kept", percent: 1).destroy
      def k1 = Coupon.first!.touch
      def k2 = Coupon.first!.save
      def k3 = Coupon.first!.save!

    RUBY
  ]
}.freeze
CASES = [
  ["destroy", nil, ":odd", "Customer#k0"],
  ["touch", nil, ":odd", "Customer#k1"],
  ["save", nil, ":odd", "Customer#k2"],
  ["save!", nil, ":odd", "Customer#k3"]
].freeze
