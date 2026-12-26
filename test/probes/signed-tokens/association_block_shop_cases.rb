# The block of an association can answer find_by the same way, for the
# collection, the relation made from it, and the class it scopes. The value
# is what a run of Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_row.rb" => "class OddRow\n  def id = 1\nend\n"
  },
  "insert" => [
    ["app/models/coupon.rb", "    def paid_total", "    def find_by(*) = OddRow.new\n\n"],
    ["app/models/order.rb", "  belongs_to :customer", <<~'RUBY'.gsub(/^(?=.)/, "  ")]
      generates_token_for :visit

      def self.visitor(token) = find_by_token_for(:visit, token)
      def self.signed(token) = find_signed(token)
      def k0(coupon) = Coupon.find(coupon.id).orders.find_by_token_for(:visit, generate_token_for(:visit))
      def k1(coupon) = Coupon.find(coupon.id).orders.find_signed(signed_id)

    RUBY
  ]
}.freeze
ODD = "Instance[%w[OddRow Object Kernel BasicObject]]"
CASES = [
  ["find_by_token_for on a collection with a find_by", nil, ODD, "Order#k0"],
  ["find_signed on a collection with a find_by", nil, ODD, "Order#k1"],
  ["find_by_token_for of a class inside such a collection", nil, ODD, "Order.visitor"],
  ["find_signed of a class inside such a collection", nil, ODD, "Order.signed"]
].freeze
