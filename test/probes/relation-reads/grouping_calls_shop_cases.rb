# A group in place, or the scoping of a grouped relation around a call,
# makes count of a relation that no signature calls grouped a Hash, so
# such a call in a checked file leaves count and size untyped. The values
# are what Active Record 8.1 gives at run time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def c8 = Order.group(:status).scoping { counted }
      def counted = Order.count
      def c12 = Order.where(id: 0).tap { |orders| orders.group!(:status) }.count

    RUBY
  ]
}.freeze
CASES = [
  ["c8 count inside the scoping of a grouped relation", nil, "{}", "Customer#counted"],
  ["c12 grouped in place", nil, "{}", "Customer#c12"]
].freeze
