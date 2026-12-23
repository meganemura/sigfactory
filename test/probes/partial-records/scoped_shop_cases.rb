# A relation that some code projects after it was typed, or that runs a
# class method of its model: the records that the method reads hold the
# columns the query names, and their id is nil where the key is not one.
# The values are what Active Record 8.1 gives at run time for one order in
# SQLite.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/projection.rb" => <<~RUBY
      class Projection
        def full
          rows = Order.all
          rows.first!.id
        end

        def class_method = Order.select(:status).key
        def scope_then_class_method = Order.select(:status).where(status: "paid").key
        def through_a_local
          rows = Order.select(:status)
          rows.key
        end
        def through_an_association(customer) = customer.orders.select(:status).key
        def through_a_named_scope = Order.thin.key
      end
    RUBY
  },
  "insert" => [
    ["app/models/order.rb", "  belongs_to :customer", <<~RUBY.gsub(/^(?=.)/, "  ")]
      scope :thin, -> { select(:status) }
      def self.key = first!.id
    RUBY
  ]
}.freeze
CASES = [
  ["the class method that reads a record, on a projected relation", nil, "nil", "Order.key"]
].freeze
