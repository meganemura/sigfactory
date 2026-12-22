# A default scope or an association that groups or extends the relation
# changes what count, size, to_a, and any? give on the model, on its
# relations, and on the collection. The values are what Active Record 8.1
# gives at run time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_reads.rb" => <<~RUBY
      module OddReads
        def count(*) = :odd
        def to_a = :odd
        def any?(*) = :odd
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")],
      has_many :by_status, -> { group(:status) }, class_name: "Order"
      has_many :odd_orders, class_name: "Order", extend: OddReads

      def c4 = by_status.count
      def c5 = by_status.where(id: 0).count
      def c9 = odd_orders.count
      def c10 = odd_orders.where(id: 0).to_a
      def c15 = Comment.count
      def c16 = Comment.where(id: 0).size
      def c17 = Coupon.count
      def c18 = Coupon.where(id: 0).to_a

    RUBY
    ["app/models/comment.rb", "  belongs_to :commentable", "  default_scope { group(:body) }\n"],
    ["app/models/coupon.rb", "  attribute :code", "  default_scope { extending(OddReads) }\n"]
  ]
}.freeze
CASES = [
  ["c4 collection its scope groups", nil, "{}", "Customer#c4"],
  ["c5 query through a collection its scope groups", nil, "{}", "Customer#c5"],
  ["c9 collection with extend:", nil, ":odd", "Customer#c9"],
  ["c10 query through a collection with extend:", nil, ":odd", "Customer#c10"],
  ["c15 default scope groups, on the class", nil, "{}", "Customer#c15"],
  ["c16 default scope groups, on a relation", nil, "{}", "Customer#c16"],
  ["c17 default scope extends, on the class", nil, ":odd", "Customer#c17"],
  ["c18 default scope extends, on a relation", nil, ":odd", "Customer#c18"]
].freeze
