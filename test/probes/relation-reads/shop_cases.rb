# count and size give an Integer, and to_a an Array of the model's
# records, only on a relation that nothing groups and nothing extends.
# A merged relation, the scoping around a call, and a group in place each
# change what a relation the signatures name gives. The values are what
# Active Record 8.1 gives at run time on empty tables.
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
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def c0 = Order.where(id: 0).count
      def c1 = Order.where(id: 0).to_a
      def c2 = Order.where(id: 0).any?
      def c3 = Order.all.where(id: 0).size
      def c6 = Order.where(id: 0).merge(Order.group(:status)).count
      def c7 = Order.where(id: 0).merge(Order.group(:status)).size
      def c11 = Order.where(id: 0).extending(OddReads).any?
      def c13 = Order.where(id: 0).merge(Order.extending(OddReads)).count
      def c14 = Order.where(id: 0).group(:status).count

    RUBY
  ]
}.freeze
CASES = [
  ["c0 control count", nil, "0", "Customer#c0"],
  ["c1 control to_a", nil, "[]", "Customer#c1"],
  ["c2 control any?", nil, "false", "Customer#c2"],
  ["c3 control size", nil, "0", "Customer#c3"],
  ["c6 merge of a grouped relation, count", nil, "{}", "Customer#c6"],
  ["c7 merge of a grouped relation, size", nil, "{}", "Customer#c7"],
  ["c11 extending", nil, ":odd", "Customer#c11"],
  ["c13 merge of an extended relation", nil, ":odd", "Customer#c13"],
  ["c14 group", nil, "{}", "Customer#c14"]
].freeze
