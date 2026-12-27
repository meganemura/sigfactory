# The control: nothing of the app answers these calls, so each keeps its
# type. touch gives [nil, nil] where a callback raises Rollback, true where
# the row was written, and nil for a record that is destroyed; destroy
# gives false where a callback halts it. The values are what a run of
# Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def c0 = Coupon.first!.touch
      def c1 = Coupon.first!.destroy
      def c2 = Customer.where(id: 0).destroy_all
      def c3 = orders.where(id: 0).destroy_all
      def c4 = Customer.destroy_all
      def c5 = Order.where(id: 0).delete_all
      def c6 = orders.where(id: 0).update_all(note: "x")
      def c7 = Coupon.first!.save
      def c8 = Coupon.first!.save!
      def c9 = Coupon.first!.update(percent: 3)
      def c10 = Coupon.first!.destroy!
      def c11 = Coupon.first!.delete { 1 }

    RUBY
  ]
}.freeze
CASES = [
  ["c0 touch", nil, "true", "Customer#c0"],
  ["c0 touch rolled back", nil, "[nil, nil]", "Customer#c0"],
  ["c1 destroy halted", nil, "false", "Customer#c1"],
  ["c2 destroy_all", nil, "[]", "Customer#c2"],
  ["c3 destroy_all of an association relation", nil, "[]", "Customer#c3"],
  ["c4 destroy_all of the class", nil, "[]", "Customer#c4"],
  ["c5 delete_all", nil, "0", "Customer#c5"],
  ["c6 update_all of an association relation", nil, "0", "Customer#c6"],
  ["c7 save", nil, "true", "Customer#c7"],
  ["c8 save!", nil, "true", "Customer#c8"],
  ["c9 update", nil, "true", "Customer#c9"],
  ["c11 delete", nil, "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object]]", "Customer#c11"],
  ["c10 destroy!", nil, "true", "Customer#c10"]
].freeze
