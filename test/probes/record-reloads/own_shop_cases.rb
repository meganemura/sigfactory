# A definition of the app that answers reload gives what it gives: on the
# model, on a module of one model, or on a subclass.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_reloads.rb" => "module OddReloads\n  def reload(*) = (super; :odd)\nend\n",
    "app/models/gift_coupon.rb" => "class GiftCoupon < Coupon\n  def reload(*) = (super; :odd)\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def r0 = Comment.first!.reload
      def r1 = Order.first!.reload
      def r2 = Coupon.first!.reload

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", "  include OddReloads\n"],
    ["app/models/order.rb", "  belongs_to :customer", "  prepend OddReloads\n"]
  ]
}.freeze
CASES = [
  ["an included reload", nil, ":odd", "Customer#r0"],
  ["a prepended reload", nil, ":odd", "Customer#r1"],
  ["a reload of a subclass", nil, ":odd", "Customer#r2"]
].freeze
