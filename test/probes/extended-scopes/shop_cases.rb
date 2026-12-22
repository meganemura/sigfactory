# An association's scope can extend the relation with a module that
# answers where. An enum's scope and a named scope call where on that
# relation, so they return what the module returns, also from the model's
# class while the association scopes it.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/customer.rb", "  has_one :last_order", <<~RUBY.gsub(/^(?=.)/, "  ")]
      module Shadow
        def where(*) = "other"
      end
      has_many :shadowed_orders, -> { extending(Shadow) }, class_name: "Order"

      def extended_enum = shadowed_orders.pending
      def scoped_enum = shadowed_orders.scoping { Order.pending }
      def scoped_named = shadowed_orders.scoping { Order.placed }
      def extended_where = shadowed_orders.where(id: 1)
      def extended_twice = shadowed_orders.order(:id).where(id: 1)
      def class_where = Order.where(id: 1)

    RUBY
  ]
}.freeze
CASES = [
  ["enum scope of an extended association", nil, '"other"', "Customer#extended_enum"],
  ["enum scope of the class in an extended scope", nil, '"other"', "Customer#scoped_enum"],
  ["named scope of the class in an extended scope", nil, '"other"', "Customer#scoped_named"],
  ["where of an extended association", nil, '"other"', "Customer#extended_where"],
  ["where after another query of an extended association", nil, '"other"', "Customer#extended_twice"],
  ["where of the class, called inside shadowed_orders.scoping", nil, '"other"', "Customer#class_where"]
].freeze
