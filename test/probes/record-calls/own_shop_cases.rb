# touch, destroy, and the calls that destroy a relation's records give what
# Active Record's own methods give only where nothing of the app answers
# them: a model, a subclass, a module on either, or a relation's extension.
# The values are what a run of Active Record 8.1 gives, whose Instance
# names the class first.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_calls.rb" => "module OddCalls\n  def touch(*) = :odd\n  def destroy = :odd\nend\n",
    "app/models/odd_destroys.rb" => "module OddDestroys\n  def destroy_all(*) = :odd\n  def destroy_by(*) = :odd\n  def with(*) = :odd\n  def with_recursive(*) = :odd\nend\n",
    "app/models/gift_coupon.rb" => "class GiftCoupon < Coupon\n  def destroy = :odd\n  def freeze = :odd\nend\n"
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :odd_orders, class_name: "Order", extend: OddDestroys

      def r0 = Comment.new.touch
      def r1 = Order.new.destroy
      def r3 = Coupon.first!.destroy
      def r9 = Coupon.first!.delete
      def r4 = odd_orders.where(id: 0).destroy_all
      def r5 = odd_orders.where(id: 0).destroy_by(id: 1)
      def r6 = Customer.extending(OddDestroys).destroy_all
      def r7 = Customer.extending(OddDestroys).with(a: Customer.all)
      def r8 = odd_orders.where(id: 0).with_recursive(a: [])

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", "  include OddCalls\n"],
    ["app/models/order.rb", "  belongs_to :customer", "  prepend OddCalls\n"]
  ]
}.freeze
CASES = [
  ["r0 included touch", nil, ":odd", "Customer#r0"],
  ["r1 prepended destroy", nil, ":odd", "Customer#r1"],
  ["r3 destroy of a subclass", nil, ":odd", "Customer#r3"],
  ["r9 subclass freeze", nil, ":odd", "Customer#r9"],
  ["r4 extended destroy_all", nil, ":odd", "Customer#r4"],
  ["r5 extended destroy_by", nil, ":odd", "Customer#r5"],
  ["r6 extending destroy_all", nil, ":odd", "Customer#r6"],
  ["r7 extending with", nil, ":odd", "Customer#r7"],
  ["r8 extended with_recursive", nil, ":odd", "Customer#r8"]
].freeze
