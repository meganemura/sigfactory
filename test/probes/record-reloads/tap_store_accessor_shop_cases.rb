# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: store_accessor :preferences, :tap.
# [name, nil, run-time value, target]
SHOP = { "insert" => [["app/models/customer.rb", "  normalizes :email", "  store_accessor :preferences, :tap\n  def r0 = Customer.first!.reload\n\n"]] }.freeze
CASES = [["store_accessor", nil, "nil", "Customer#r0"]].freeze
