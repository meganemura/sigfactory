# A default scope that groups or extends, and a class method that a grouped
# relation calls, change what a read gives after limit. The values are what
# Active Record 8.1 gives at run time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "app/models/odd_limit.rb" => "module OddLimit\n  def limit(*) = :odd\nend\n" },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :odd_orders, class_name: "Order", extend: OddLimit

      def t1 = odd_orders.limit(1)
      def t2 = odd_orders.where(id: 0).limit(1)
      def t3 = Comment.limit(1).count
      def t4 = Coupon.limit(1)
      def t5 = Coupon.where(id: 0).limit(1)
      def t6 = Order.group(:status).capped

    RUBY
    ["app/models/order.rb", "class Order < ApplicationRecord\n", "  def self.capped = limit(1).count\n"],
    ["app/models/comment.rb", "  belongs_to :commentable", "  default_scope { group(:body) }\n"],
    ["app/models/coupon.rb", "  attribute :code", "  default_scope { extending(OddLimit) }\n"]
  ]
}.freeze
CASES = [
  ["t1 collection with extend:", nil, ":odd", "Customer#t1"],
  ["t2 query through a collection with extend:", nil, ":odd", "Customer#t2"],
  ["t3 default scope groups", nil, "{}", "Customer#t3"],
  ["t4 default scope extends, on the class", nil, ":odd", "Customer#t4"],
  ["t5 default scope extends, on a relation", nil, ":odd", "Customer#t5"],
  ["t6 a class method on a grouped relation", nil, "{}", "Customer#t6"]
].freeze
