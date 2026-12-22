# Inside the scoping of a collection, the model's own object gives an
# association relation. A shop of its own, since a call of scoping keeps
# every count of the app untyped. The values are what Active Record 8.1
# gives at run time on empty tables.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]],
      def s3 = orders.scoping { Order.limit(1).class.name }
      def s9 = Order.limit(1).to_a

    RUBY
}.freeze
CASES = [
  ["s3 limit in a collection's scoping", nil, "\"Order::ActiveRecord_AssociationRelation\"", "Customer#s3"],
  ["s9 the records where some code scopes", nil, "[]", "Customer#s9"]
].freeze
